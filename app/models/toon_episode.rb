# frozen_string_literal: true

# One Brethreign Toons episode, written in the Toons studio (Admin → Toons
# studio) by a team member given the "toons" area. It is posted as the
# BrethreignToons account, in the Toons room, as the next part of its series,
# in the same shape as every episode so far: intro, the question, the verses,
# when it returns, and a follow-the-series link. Publish now or schedule it.
class ToonEpisode
  include ActiveModel::Model
  include ActiveModel::Attributes

  ACCOUNT = "BrethreignToons"
  ROOM = "toons"
  ZONE = "Africa/Lagos"
  SLOT_HOUR = 18 # episodes go out at 6pm Lagos

  attribute :series_id, :integer
  attribute :episode, :integer
  attribute :title, :string
  attribute :intro, :string
  attribute :question, :string
  attribute :references, :string
  attribute :returns, :string
  attribute :publish_at, :string
  attr_accessor :strip

  validates :series_id, :title, :intro, presence: true
  validates :title, length: { maximum: 120 }
  validates :intro, length: { maximum: 2_000 }
  validates :episode, numericality: { only_integer: true, greater_than: 0 }
  validate :series_is_a_toon
  validate :strip_is_attached
  validate :episode_is_free

  def self.account = User.find_by(username: ACCOUNT)
  def self.room = Room.find_by(slug: ROOM)
  def self.series_list = account ? Series.where(user: account).order(:id).to_a : []

  # The next free episode number in each series, for the form.
  def self.next_episodes
    series_list.to_h { |s| [ s.id, s.posts.maximum(:series_position).to_i + 1 ] }
  end

  # Today at 6pm Lagos, or tomorrow's if that has passed.
  def self.next_slot
    now = Time.current.in_time_zone(ZONE)
    slot = now.change(hour: SLOT_HOUR)
    slot <= now ? slot + 1.day : slot
  end

  def series = @series ||= Series.find_by(id: series_id, user: self.class.account)

  def publish_time
    return nil if publish_at.blank?

    Time.find_zone(ZONE).parse(publish_at.to_s)
  rescue ArgumentError
    nil
  end

  def scheduled? = publish_time.present? && publish_time > Time.current

  def post_title = "#{series.title} · Episode #{episode}: #{title.strip}"

  def returns_line
    return returns.strip if returns.present?

    day = (publish_time || Time.current).in_time_zone(ZONE).strftime("%A")
    "A new Brethreign Toons episode every weekday. This one returns next #{day}."
  end

  def content_html
    esc = ->(text) { ERB::Util.html_escape(text.to_s.strip).gsub(/\r?\n/, "<br>") }
    url = Rails.application.routes.url_helpers.series_url(series, host: "brethreign.com", protocol: "https")
    parts = [ esc.(intro) ]
    parts << "💬 <strong>#{esc.(question)}</strong>" if question.present?
    parts << "📖 #{esc.(references)}" if references.present?
    parts << esc.(returns_line)
    parts << %(🔔 <strong>Follow this series</strong> to get every new episode: <a href="#{url}">#{url.delete_prefix('https://')}</a>)
    "<div>#{parts.join('<br><br>')}</div>"
  end

  # Builds and saves the post. Returns it, or nil with errors here.
  def save
    return nil unless valid?

    post = Post.new(user: self.class.account, room: self.class.room, series: series, series_position: episode,
                    kind: :breath, long_form: true, allow_comments: true, title: post_title, content: content_html,
                    status: scheduled? ? :scheduled : :published, scheduled_for: (publish_time if scheduled?))
    post.images.attach(strip)
    return post if post.save

    post.errors.full_messages.each { |m| errors.add(:base, m) }
    nil
  end

  private

  def series_is_a_toon
    errors.add(:series_id, "isn't a Brethreign Toons series") if series_id.present? && series.nil?
  end

  def strip_is_attached
    errors.add(:strip, "is needed (the comic strip image)") if strip.blank?
  end

  def episode_is_free
    return unless series && episode.to_i.positive?

    taken = series.posts.where(series_position: episode).where.not(status: :archived).exists?
    errors.add(:episode, "#{episode} of #{series.title} already exists") if taken
  end
end
