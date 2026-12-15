# frozen_string_literal: true

# The welcome page's numbers, worked out in one place so every figure on the
# page agrees: "295 members", "help us reach 1,000", "you could be #296" and
# "in 16 countries" all come from the same count.
#
# A member is every account that has joined (the number the team quotes),
# minus anyone moderators have banned and the house accounts that aren't people
# (the anonymous-stories account and the site health check).
# Countries are the distinct countries those members have visited from (Ahoy).
#
# Cached as plain numbers for an hour; if the cache store fails, the numbers
# are worked out directly (the busiest page must never fail because of caching).
class LandingNumbers
  CACHE_KEY = "landing/numbers/v5" # v5: + the nations themselves; v4: house accounts left out; v3: + prayers this month; v2: every member who joined
  TTL = 5.minutes
  BLOCKED = %i[banned].freeze
  HOUSE_USERNAMES = %w[brethreign_stories BrethreignToons].freeze

  # The most flags the welcome page's ring holds.
  NATIONS_SHOWN = 16

  attr_reader :members, :countries, :prayers, :nations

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
    User.where.not(id: UserRiskProfile.where(risk_level: BLOCKED).select(:user_id))
        .where.not(username: HOUSE_USERNAMES)
        .where.not(email: SiteHealthCheck::EMAIL)
  end

  def self.compute
    {
      members: members_scope.count,
      countries: Ahoy::Visit.where(user_id: members_scope.select(:id)).where.not(country: [ nil, "", "??" ]).distinct.count(:country),
      # The countries themselves (two-letter codes), the ones with most members first.
      nations: Ahoy::Visit.where(user_id: members_scope.select(:id)).where("country ~ '^[A-Z]{2}$'").group(:country)
                          .order(Arel.sql("COUNT(DISTINCT user_id) DESC, country")).limit(NATIONS_SHOWN).pluck(:country),
      # Times members stood with someone in prayer in the last 30 days.
      prayers: PrayerIntercession.where(created_at: 30.days.ago..).count
    }
  end

  def initialize(members: 0, countries: 0, prayers: 0, nations: [])
    @nations = Array(nations).map(&:to_s).grep(/\A[A-Z]{2}\z/).first(NATIONS_SHOWN)
    @members = members.to_i
    @countries = countries.to_i
    @prayers = prayers.to_i
  end

  # The next round thousand: 1,000 until we pass it, then 2,000 and so on.
  def goal = (members / 1000 + 1) * 1000
  def next_member = members + 1
  def percent = goal.zero? ? 0 : [ (members * 100.0 / goal).round(1), 100 ].min
  def any? = members.positive?

  # A country's flag, from its two-letter code ("GH" becomes 🇬🇭).
  def self.flag(code) = code.to_s.upcase.each_char.map { |letter| (letter.ord + 127_397).chr(Encoding::UTF_8) }.join
end
