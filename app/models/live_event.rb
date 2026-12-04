# frozen_string_literal: true

# Live Moments: a big night (a concert, crossover, a conference) that members
# follow together. Members post short updates and check in ("I'm there" /
# "Watching from home"); anyone can read along from a shared link, which is
# how it brings new people in.
class LiveEvent < ApplicationRecord
  has_many :live_updates, dependent: :delete_all
  has_many :live_checkins, dependent: :delete_all
  has_many :live_viewers, dependent: :delete_all

  validates :title, :slug, :starts_at, :ends_at, presence: true
  validates :slug, uniqueness: true, format: { with: /\A[a-z0-9-]+\z/ }

  # Shown in the feed (with a countdown) from 12 hours before it starts until it ends.
  scope :showing, -> { where(starts_at: ..12.hours.from_now, ends_at: Time.current..).order(:starts_at) }

  def self.current = showing.first

  def to_param = slug

  YT_ID = /\A[\w-]{6,40}\z/
  validates :youtube_video_id, :youtube_channel_id, format: { with: YT_ID }, allow_blank: true

  # The organisers' own YouTube live stream, played inside the page with
  # YouTube's official embed: a given video, else whatever the channel has live.
  def stream? = youtube_video_id.present? || youtube_channel_id.present?

  def stream_embed_url
    query = "playsinline=1&rel=0&modestbranding=1"
    if youtube_video_id.present?
      "https://www.youtube.com/embed/#{youtube_video_id}?#{query}"
    elsif youtube_channel_id.present?
      "https://www.youtube.com/embed/live_stream?channel=#{youtube_channel_id}&#{query}"
    end
  end

  def stream_watch_url
    if youtube_video_id.present? then "https://www.youtube.com/watch?v=#{youtube_video_id}"
    elsif youtube_channel_id.present? then "https://www.youtube.com/channel/#{youtube_channel_id}/live"
    end
  end
  def live? = starts_at <= Time.current && ends_at > Time.current
  def ended? = ends_at <= Time.current

  def wall = live_updates.where(removed: false).includes(user: { profile: { avatar_attachment: :blob } }).order(created_at: :desc)
  def there_count = live_checkins.where(kind: "there").count
  def home_count = live_checkins.where(kind: "home").count

  def host_updates = wall.joins(:user).where(users: { role: User.roles.slice("admin", "super_admin").values })

  LAGOS = ActiveSupport::TimeZone["Africa/Lagos"]

  before_validation -> { self.slug = title.to_s.parameterize.first(60) if slug.blank? && title.present? }
  validate -> { errors.add(:ends_at, "must be after the start") if starts_at && ends_at && ends_at <= starts_at }

  # The admin form works in Lagos time ("2026-12-31T22:00").
  def starts_at_lagos = starts_at&.in_time_zone(LAGOS)&.strftime("%Y-%m-%dT%H:%M")
  def ends_at_lagos = ends_at&.in_time_zone(LAGOS)&.strftime("%Y-%m-%dT%H:%M")
  def starts_at_lagos=(value)
    self.starts_at = LAGOS.parse(value.to_s) if value.present?
  end

  def ends_at_lagos=(value)
    self.ends_at = LAGOS.parse(value.to_s) if value.present?
  end

  # Paste any YouTube link (a video, a /live/ link, youtu.be, or a channel)
  # and keep just the id.
  def stream_link = stream_watch_url

  def stream_link=(value)
    link = value.to_s.strip
    self.youtube_video_id = nil
    self.youtube_channel_id = nil
    @bad_stream = false
    return if link.blank?

    if (channel = link[%r{youtube\.com/channel/(UC[\w-]{10,40})}, 1] || link[/\A(UC[\w-]{20,40})\z/, 1])
      self.youtube_channel_id = channel
    elsif (video = link[%r{(?:v=|youtu\.be/|/live/|/embed/|/shorts/)([\w-]{6,20})}, 1] || link[/\A([\w-]{11})\z/, 1])
      self.youtube_video_id = video
    else
      @bad_stream = true
    end
  end

  validate -> { errors.add(:base, "That doesn't look like a YouTube video or channel link") if @bad_stream }

  def status
    return :ended if ended?
    live? ? :live : :upcoming
  end

  # How the night went, for the admin page.
  def results
    window = starts_at..(ended? ? ends_at + 6.hours : Time.current)
    pattern = "%/live/#{slug}%"
    views = Ahoy::Event.where(time: window).where("properties->>'path' LIKE ? OR properties->>'url' LIKE ?", "/live/#{slug}%", pattern)
    arrivals = Ahoy::Visit.where(started_at: window).where("landing_page LIKE ?", pattern)
    {
      visits: views.distinct.count(:visit_id),
      members_viewing: views.where.not(user_id: nil).distinct.count(:user_id),
      arrivals: arrivals.count,
      joined: User.where(id: arrivals.where.not(user_id: nil).select(:user_id)).where(created_at: window).count,
      watching_now: live? ? LiveViewer.watching(self) : 0,
      updates: live_updates.where(removed: false).count,
      there: there_count,
      home: home_count,
      cheers: cheers_count,
      top_inviters: arrivals.where(utm_source: "invite").where.not(utm_content: [ nil, "" ]).group(:utm_content).order(Arel.sql("count(*) DESC")).limit(5).count
    }
  end

  CHEERS = %w[🙌 🔥 🙏 ❤️].freeze

  # Everyone watching sees the emoji float up and the total tick over.
  def cheer!(emoji)
    LiveEvent.update_counters(id, cheers_count: 1)
    Turbo::StreamsChannel.broadcast_append_to(self, :wall, target: "live_burst", partial: "live_events/float", locals: { emoji: emoji })
    Turbo::StreamsChannel.broadcast_update_to(self, :wall, target: ActionView::RecordIdentifier.dom_id(self, :cheers),
                                                           html: ActiveSupport::NumberHelper.number_to_delimited(reload.cheers_count))
  end

  def broadcast_counts
    Turbo::StreamsChannel.broadcast_replace_to(self, :wall, target: ActionView::RecordIdentifier.dom_id(self, :counts),
                                                           partial: "live_events/counts", locals: { event: self })
  end
end
