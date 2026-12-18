# frozen_string_literal: true

# A comment on a reel. Short, plain text; checked for offensive language before
# it saves. The reel's owner, the writer or an admin can take it down.
class ReelComment < ApplicationRecord
  MAX = 500

  belongs_to :reel, counter_cache: :comments_count
  belongs_to :user

  scope :visible, -> { where(removed_at: nil).joins(:user).merge(User.active) }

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

  def language_is_clean
    return if user&.moderation_exempt?

    errors.add(:base, CleanLanguage::MESSAGE) if CleanLanguage.offensive?(body)
  end
end
