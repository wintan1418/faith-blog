# frozen_string_literal: true

# Live Moments: a big night (a concert, crossover, a conference) that members
# follow together. Members post short updates and check in ("I'm there" /
# "Watching from home"); anyone can read along from a shared link, which is
# how it brings new people in.
class LiveEvent < ApplicationRecord
  has_many :live_updates, dependent: :delete_all
  has_many :live_checkins, dependent: :delete_all

  validates :title, :slug, :starts_at, :ends_at, presence: true
  validates :slug, uniqueness: true, format: { with: /\A[a-z0-9-]+\z/ }

  # Shown in the feed (with a countdown) from 12 hours before it starts until it ends.
  scope :showing, -> { where(starts_at: ..12.hours.from_now, ends_at: Time.current..).order(:starts_at) }

  def self.current = showing.first

  def to_param = slug
  def live? = starts_at <= Time.current && ends_at > Time.current
  def ended? = ends_at <= Time.current

  def wall = live_updates.where(removed: false).includes(user: { profile: { avatar_attachment: :blob } }).order(created_at: :desc)
  def there_count = live_checkins.where(kind: "there").count
  def home_count = live_checkins.where(kind: "home").count

  def host_updates = wall.joins(:user).where(users: { role: User.roles.slice("admin", "super_admin").values })

  def broadcast_counts
    Turbo::StreamsChannel.broadcast_replace_to(self, :wall, target: ActionView::RecordIdentifier.dom_id(self, :counts),
                                                           partial: "live_events/counts", locals: { event: self })
  end
end
