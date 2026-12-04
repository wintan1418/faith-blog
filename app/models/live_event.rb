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
