# frozen_string_literal: true

# Following: who a member follows, who follows them, and the people they said
# "Not interested" to in Brethren you may know.
module User::Following
  extend ActiveSupport::Concern

  # A member's first two weeks: their posts are lifted in the feed and carry
  # a small "New to Brethreign" tag, so they get seen and followed.
  NEWCOMER_FOR = 14.days
  # Under this many followers a member counts as quiet (follow suggestions mix them in).
  QUIET_FOLLOWERS = 3

  included do
    scope :newcomers, ->(within = NEWCOMER_FOR) { where(created_at: within.ago..) }
    scope :quiet, lambda {
      where("(SELECT COUNT(*) FROM follows WHERE follows.following_id = users.id) < ?", QUIET_FOLLOWERS)
    }

    has_many :suggestion_dismissals, dependent: :delete_all
    has_many :dismissed_as_suggestion, class_name: "SuggestionDismissal", foreign_key: :dismissed_user_id,
                                       dependent: :delete_all, inverse_of: :dismissed_user

    has_many :active_follows, class_name: "Follow", foreign_key: :follower_id, dependent: :destroy
    has_many :passive_follows, class_name: "Follow", foreign_key: :following_id, dependent: :destroy
    has_many :following, through: :active_follows, source: :following
    has_many :followers, through: :passive_follows, source: :follower
  end

  # The new Follow, or nil when it couldn't be made (yourself, already
  # following, or a block between you).
  def follow(user)
    return if self == user || following?(user)

    follow = Follow.create(follower: self, following: user)
    follow if follow.persisted?
  rescue ActiveRecord::RecordNotUnique
    nil # a double tap: the other request just made this follow
  end

  def unfollow(user)
    active_follows.find_by(following: user)&.destroy
  end

  def following?(user)
    following.include?(user)
  end

  def newcomer?(now = Time.current)
    created_at.present? && created_at > now - NEWCOMER_FOR
  end

  def followers_count
    followers.count
  end

  def following_count
    following.count
  end
end
