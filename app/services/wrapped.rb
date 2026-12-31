# frozen_string_literal: true

# Year One, Brethreign's year-end story: which year it tells, and when the
# feed invites members to open it. The page itself stays open after that.
module Wrapped
  YEAR = 2026
  OPENS = Date.new(2026, 12, 31)
  INVITE_UNTIL = Date.new(2027, 1, 31)
  # A new key on 31 Dec 2026: the first one was also set on opening, so the
  # card vanished after one look. Everyone gets it back once.
  CARD_KEY = "year-one-#{YEAR}".freeze

  SHARE_PURPOSE = :year_one

  def self.year = YEAR

  # The member's public Year One link (/year-one/<token>), so a shared card
  # can be opened. A signed id, not the username, so nobody can look up
  # someone else's year by guessing names. Only members who may invite by
  # link get one (adults in good standing): everyone else's card just
  # points to brethreign.com.
  def self.share_token(user)
    user.signed_id(purpose: SHARE_PURPOSE) if user.can_invite_by_link?
  end

  def self.sharer(token)
    user = User.find_signed(token.to_s, purpose: SHARE_PURPOSE)
    user if user&.can_invite_by_link?
  end

  # The feed card shows from the 31st through January, until closed.
  def self.invite?(user, today: Date.current)
    today.between?(OPENS, INVITE_UNTIL) && !user.card_dismissed?(CARD_KEY)
  end
end
