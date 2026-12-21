# frozen_string_literal: true

# A reel someone saved to watch again (the bookmark on the reel's rail).
class ReelSave < ApplicationRecord
  belongs_to :user
  belongs_to :reel

  validates :reel_id, uniqueness: { scope: :user_id }
end
