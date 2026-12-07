# frozen_string_literal: true

# One word found in a Word Hunt, by one member. Each word can be found once.
class WordHuntFind < ApplicationRecord
  belongs_to :word_hunt
  belongs_to :user

  validates :word, presence: true, uniqueness: { scope: :word_hunt_id }

  COLORS = %w[#3cdb9d #ffd23f #ff8fab #8eaaff #ffb46b #c49af2 #7fe0e0 #b5e48c].freeze
  def color = COLORS[(id || 0) % COLORS.size]
end
