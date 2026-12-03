# frozen_string_literal: true

# The welcome page's numbers, worked out in one place so every figure on the
# page agrees: "295 members", "help us reach 1,000", "you could be #296" and
# "in 16 countries" all come from the same count.
#
# A member is an active account (not deactivated, not the site health check)
# that moderators haven't suspended or banned. The writing bots post as Pages
# run by a real member, so there are no bot accounts to leave out.
# Countries are the distinct countries those members have visited from (Ahoy).
#
# Cached as plain numbers for an hour; if the cache store fails, the numbers
# are worked out directly (the busiest page must never fail because of caching).
class LandingNumbers
  CACHE_KEY = "landing/numbers/v1"
  TTL = 1.hour
  BLOCKED = %i[suspended banned].freeze

  attr_reader :members, :countries

  def self.current
    data = begin
      Rails.cache.fetch(CACHE_KEY, expires_in: TTL) { compute }
    rescue StandardError => e
      Rails.logger.warn("[landing] cache unavailable (#{e.class}: #{e.message}); computing the numbers directly")
      compute
    end
    new(**data)
  end

  def self.members_scope
    User.active.where.not(id: UserRiskProfile.where(risk_level: BLOCKED).select(:user_id))
  end

  def self.compute
    {
      members: members_scope.count,
      countries: Ahoy::Visit.where(user_id: members_scope.select(:id)).where.not(country: [ nil, "", "??" ]).distinct.count(:country)
    }
  end

  def initialize(members: 0, countries: 0)
    @members = members.to_i
    @countries = countries.to_i
  end

  # The next round thousand: 1,000 until we pass it, then 2,000 and so on.
  def goal = (members / 1000 + 1) * 1000
  def next_member = members + 1
  def percent = goal.zero? ? 0 : [ (members * 100.0 / goal).round(1), 100 ].min
  def any? = members.positive?
end
