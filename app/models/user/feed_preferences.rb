# frozen_string_literal: true

# How a member's feed is set up: the categories they picked, whether room
# posts come along, when they last saw the top, and the cards they closed.
module User::FeedPreferences
  extend ActiveSupport::Concern

  FEED_SEEN_THROTTLE = 1.minute

  # Cards this person closed, remembered across devices ("join-12", "release-3", "onboard-feed").
  DISMISSED_CARDS_KEPT = 300
  DISMISSAL_KEY = /\A[a-z0-9_-]{1,60}\z/

  # Posts made inside rooms stay in their rooms unless the member asks for them
  # on the main feed (the switch in "Make your feed yours"). Kept beside the
  # categories as its own marker, which FeedCategories.normalize ignores.
  ROOMS_IN_FEED = "rooms"

  class_methods do
    def dismissal_key(raw) = raw.to_s.delete_prefix("fc:").downcase.presence&.then { |k| k if k.match?(DISMISSAL_KEY) }
  end

  # Remember that they looked at the top of the feed (drives the New posts
  # pill and the "New" dots). At most one write a minute, and never backwards.
  def mark_feed_seen!(at = Time.current)
    return false if feed_seen_at && feed_seen_at > at - FEED_SEEN_THROTTLE

    update_column(:feed_seen_at, at)
    true
  end

  def card_dismissed?(key) = dismissed_cards.include?(User.dismissal_key(key))

  def dismiss_card!(key)
    key = User.dismissal_key(key)
    return false unless key
    return true if dismissed_cards.include?(key)

    update_column(:dismissed_cards, (dismissed_cards + [ key ]).last(DISMISSED_CARDS_KEPT))
  end

  # "Make your feed yours": the categories they picked for the main feed
  # (FeedCategories keys). Empty means everything.
  def feed_mix = FeedCategories.normalize(feed_categories)

  def rooms_in_feed? = Array(feed_categories).include?(ROOMS_IN_FEED)
end
