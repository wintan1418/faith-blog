# frozen_string_literal: true

# One "Today's leaders" post a day (see Engagement::DailyBoard).
class DailyLeaderboard < ApplicationRecord
  belongs_to :post, optional: true
  validates :board_on, presence: true, uniqueness: true
end
