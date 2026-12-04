# frozen_string_literal: true

# Brotherly's daily allowance: each member gets DAILY uses a day (Lagos),
# counted only when Brotherly actually answered.
class BrotherlyUse < ApplicationRecord
  DAILY = 5

  belongs_to :user

  def self.today = Time.current.in_time_zone("Africa/Lagos").to_date

  def self.used_today(user) = where(user: user, day: today).pick(:uses).to_i

  def self.remaining(user) = [ DAILY - used_today(user), 0 ].max

  # One more use today; atomic, so two quick taps can't both slip through.
  def self.record!(user)
    upsert({ user_id: user.id, day: today, uses: 1, created_at: Time.current, updated_at: Time.current },
           unique_by: %i[user_id day],
           on_duplicate: Arel.sql("uses = brotherly_uses.uses + 1, updated_at = EXCLUDED.updated_at"))
  end
end
