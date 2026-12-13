# frozen_string_literal: true

# "Iron sharpens iron": each week a member names one thing they will do, then
# comes back and says how it went. One per member per week.
class CommunityCheckin < ApplicationRecord
  belongs_to :community
  belongs_to :user

  enum :status, { open: 0, done: 1, missed: 2 }, prefix: :is, validate: true

  validates :goal, presence: true, length: { maximum: 280 }
  validates :outcome, length: { maximum: 500 }, allow_blank: true
  validates :week_on, presence: true, uniqueness: { scope: [ :community_id, :user_id ] }

  def self.this_week = Date.current.beginning_of_week

  # How many weeks in a row this member kept their word, up to last week.
  def self.streak_for(community, user)
    weeks = where(community: community, user: user, status: :done).where(week_on: ...this_week).order(week_on: :desc).pluck(:week_on)
    expected = this_week - 7
    weeks.take_while { |w| (w == expected).tap { expected -= 7 } }.size
  end
end
