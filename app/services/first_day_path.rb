# frozen_string_literal: true

# The first-day path on the feed: five small steps for someone who just
# joined (a photo, a headline, follow 5 people, a first breath, a Room).
# Each step ticks itself from what they have really done. A step that is
# newly done pops with a small celebration the next time they see the feed,
# and finishing them all shows a celebration with their Brethren Card until
# they close it (so a sign-in redirect can't use it up unseen).
#
# Shown in a member's first week until it is finished or hidden. While it
# shows, the feed leaves out the getting-started list and the "Say hello"
# card, which ask for the same things. What has been seen is remembered in
# users.dismissed_cards, so there's no extra table.
class FirstDayPath
  WINDOW = 7.days
  FOLLOWS = 5
  HIDE_KEY = "first-day-path"
  DONE_KEY = "first-day-done"
  SEEN_PREFIX = "first-day-seen-"

  Step = Struct.new(:key, :title, :hint, :done, :fresh, keyword_init: true) do
    alias_method :done?, :done
    alias_method :fresh?, :fresh
  end

  # key => [title, hint], in the order members see them.
  STEPS = {
    photo: [ "Add your photo", "A face helps people know who they're talking to." ],
    headline: [ "Write a headline", "One line about what you do, like \"Nurse in Houston\"." ],
    follow: [ "Follow #{FOLLOWS} people", "Their breaths start to fill your feed." ],
    breath: [ "Take your first breath", "Say hello: your name, where you're from, what you do." ],
    room: [ "Join a Room", "Smaller spaces for prayer, study, work and more." ]
  }.freeze

  # The path for the feed, or nil when it shouldn't show.
  def self.for_feed(user)
    return nil if user.nil? || user.created_at < WINDOW.ago
    return nil if user.card_dismissed?(HIDE_KEY) || user.card_dismissed?(DONE_KEY)

    new(user)
  end

  attr_reader :user

  def initialize(user)
    @user = user
  end

  def steps
    @steps ||= begin
      done = done_keys
      STEPS.map do |key, (title, hint)|
        is_done = done.include?(key)
        Step.new(key: key, title: title, hint: hint, done: is_done,
                 fresh: is_done && !user.card_dismissed?("#{SEEN_PREFIX}#{key}"))
      end
    end
  end

  def done_count = steps.count(&:done?)
  def total = steps.size
  def complete? = done_count == total
  def next_step = steps.find { |step| !step.done? }
  def follows = @follows ||= [ user.active_follows.count, FOLLOWS ].min

  # After drawing the path: newly done steps have had their moment.
  def remember_seen!
    steps.select(&:fresh?).each { |step| user.dismiss_card!("#{SEEN_PREFIX}#{step.key}") }
  end

  private

  def done_keys
    profile = user.profile
    keys = []
    keys << :photo if profile&.avatar&.attached?
    keys << :headline if profile&.headline.present?
    keys << :follow if follows >= FOLLOWS
    keys << :breath if user.posts.published.exists?
    keys << :room if user.room_memberships.exists?
    keys
  end
end
