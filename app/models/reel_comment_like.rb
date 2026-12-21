# frozen_string_literal: true

# A heart on a reel comment.
class ReelCommentLike < ApplicationRecord
  belongs_to :user
  belongs_to :reel_comment, counter_cache: :likes_count

  validates :reel_comment_id, uniqueness: { scope: :user_id }
end
