# frozen_string_literal: true

# One finished day of 21 Days Together (see Together). `how` is "auto" when
# the day ticked itself off from what the member did, "manual" when they
# tapped Done.
class TogetherDay < ApplicationRecord
  HOWS = %w[auto manual].freeze

  belongs_to :user

  validates :day, inclusion: { in: 1..Together::DAYS }
  validates :how, inclusion: { in: HOWS }
  validates :day, uniqueness: { scope: %i[user_id year] }
end
