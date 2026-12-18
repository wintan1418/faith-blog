# frozen_string_literal: true

class ReelLike < ApplicationRecord
  belongs_to :reel, counter_cache: :likes_count
  belongs_to :user

  validates :user_id, uniqueness: { scope: :reel_id }
end
