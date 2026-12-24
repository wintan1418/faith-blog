# frozen_string_literal: true

class Room < ApplicationRecord
  extend FriendlyId
  include SearchIndexable
  friendly_id :name, use: :slugged

  # Enums
  enum :room_type, { general: 0, testimonies: 1, prayers: 2, struggles: 3, growth: 4, scripture: 5, questions: 6 }

  # Associations
  has_many :posts, dependent: :destroy
  has_many :room_memberships, dependent: :destroy
  has_many :members, through: :room_memberships, source: :user
  has_many :room_champions, dependent: :delete_all
  has_many :live_sessions, class_name: "RoomLiveSession", dependent: :destroy

  # Validations
  validates :name, presence: true, uniqueness: true, length: { maximum: 100 }
  validates :description, length: { maximum: 500 }
  validates :slug, presence: true, uniqueness: true

  # Scopes
  scope :public_rooms, -> { where(is_public: true) }
  scope :ordered, -> { order(position: :asc) }
  # Rooms whose breaths still appear in the main feed when rooms otherwise
  # stay in their rooms: prayer rooms (so the family can pray) and Toons (a
  # weekly series for everyone, which nobody would find behind a door).
  FEED_SLUGS = %w[toons].freeze
  scope :shown_in_feed, -> { prayers.or(where(slug: FEED_SLUGS)) }

  # Private rooms (is_public = false) are for their members and staff only.
  def accessible_by?(user)
    return true if is_public?
    return false unless user

    user.admin_or_moderator? || room_memberships.exists?(user: user)
  end

  # Counter cache updates
  def update_posts_count
    update_column(:posts_count, posts.published.count)
  end

  def update_members_count
    update_column(:members_count, room_memberships.count)
  end

  # Instance methods
  def moderators
    room_memberships.moderator.includes(:user).map(&:user)
  end

  def user_is_moderator?(user)
    return false unless user

    room_memberships.exists?(user: user, role: :moderator)
  end

  # This month's champions, oldest pick first.
  def current_champions
    room_champions.current.includes(user: { profile: { avatar_attachment: :blob } }).order(:created_at)
  end

  # Members who did the most for this Room in the last 30 days: replies on
  # its breaths count most, breaths of their own count too. A starting point
  # for hosts choosing champions, never shown as a score.
  def helpful_members(limit: 6)
    since = 30.days.ago
    member_ids = room_memberships.select(:user_id)
    replies = Comment.joins(:post).where(posts: { room_id: id }).where(created_at: since..)
                     .where(user_id: member_ids).group(:user_id).count
    breaths = posts.published.where(anonymous: false, created_at: since..).where(user_id: member_ids).group(:user_id).count
    scores = replies.transform_values { |n| n * 2 }.merge(breaths) { |_, a, b| a + b }
    ids = scores.sort_by { |_, score| -score }.first(limit).map(&:first)
    User.where(id: ids).includes(profile: { avatar_attachment: :blob }).index_by(&:id).values_at(*ids).compact
  end

  # Hosts run the Room: its moderators, and staff everywhere.
  def host?(user)
    return false unless user

    user.admin_or_moderator? || user_is_moderator?(user)
  end

  # The live session running now, if any.
  def live_session
    live_sessions.live.order(created_at: :desc).first
  end

  def search_indexable?
    is_public?
  end

  def search_index_urls
    [ search_url_helpers.room_url(self) ]
  end
end
