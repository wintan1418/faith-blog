# frozen_string_literal: true

# Year One, Brethreign's year-end story: which year it tells, and when the
# feed invites members to open it. The page itself stays open after that.
module Wrapped
  YEAR = 2026
  OPENS = Date.new(2026, 12, 31)
  INVITE_UNTIL = Date.new(2027, 1, 31)
  CARD_KEY = "wrapped-#{YEAR}".freeze

  def self.year = YEAR

  # The feed card shows from the 31st through January, until closed.
  def self.invite?(user, today: Date.current)
    today.between?(OPENS, INVITE_UNTIL) && !user.card_dismissed?(CARD_KEY)
  end
end
