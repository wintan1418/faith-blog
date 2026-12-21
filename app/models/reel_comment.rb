# frozen_string_literal: true

# A comment on a reel. Short, plain text; checked for offensive language before
# it saves. The reel's owner, the writer or an admin can take it down. A reply
# hangs under one top-level comment (one level deep, like Instagram), and
# comments can be liked.
class ReelComment < ApplicationRecord
  MAX = 500

  belongs_to :reel, counter_cache: :comments_count
  belongs_to :user
  belongs_to :parent, class_name: "ReelComment", optional: true, counter_cache: :replies_count
  has_many :replies, class_name: "ReelComment", foreign_key: :parent_id, inverse_of: :parent, dependent: :destroy
  has_many :comment_likes, class_name: "ReelCommentLike", dependent: :delete_all

  scope :visible, -> { where(removed_at: nil).joins(:user).merge(User.active) }
  scope :top_level, -> { where(parent_id: nil) }

  before_validation :reply_to_the_top, on: :create

  normalizes :body, with: ->(text) { text.to_s.strip }
  validates :body, presence: true, length: { maximum: MAX }
  validate :language_is_clean

  def removable_by?(viewer)
    return false unless viewer

    viewer.id == user_id || viewer.id == reel.user_id || viewer.admin? || viewer.super_admin?
  end

  def remove!
    update!(removed_at: Time.current)
    Reel.decrement_counter(:comments_count, reel_id)
  end

  private

  # Replies to a reply join the same thread, under its top-level comment.
  def reply_to_the_top
    return unless parent

    self.parent = parent.parent if parent.parent
    errors.add(:parent, "is on another reel") if parent.reel_id != reel_id
  end

  def language_is_clean
    return if user&.moderation_exempt?

    errors.add(:base, CleanLanguage::MESSAGE) if CleanLanguage.offensive?(body)
  end
end
