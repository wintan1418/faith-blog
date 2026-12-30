# frozen_string_literal: true

# "Find your people": the first people a new member should follow, so their
# feed fills with people and not just the house Pages. Of members who joined
# in late Nov to early Dec 2026, only 6% followed three or more people, and
# most never came back after their first week.
#
# In order: whoever invited them, the founder, the best "Brethren you may
# know" matches, then members who have been breathing lately (with a photo)
# taking turns with quiet ones: members with a photo and fewer than three
# followers who are new or were around in the last two weeks. The busiest
# alone would fill every card, and the quiet ones need a first follower most.
# Follow is one tap; it needs no Brethren Card, unlike Connect.
class PeopleToFollow
  Pick = Struct.new(:user, :reason, keyword_init: true)

  # The card shows until a member follows this many people (or closes it).
  ENOUGH = 3
  DISMISS_KEY = "people-to-follow"
  FOUNDER = "wintan"
  # House accounts that post for the community, not as a person.
  HOUSE = %w[brethreign_stories BrethreignToons].freeze
  RECENT = 21.days
  # Quiet members count if they joined or were around within this.
  QUIET_ACTIVE = 14.days

  def self.wanted?(user)
    user.present? && !user.card_dismissed?(DISMISS_KEY) && user.active_follows.count < ENOUGH
  end

  def self.for(user, limit: 8) = new(user).call(limit)

  # Never suggested: yourself, people you follow, people you said "Not
  # interested" to, anyone blocked either way, and the house accounts.
  # Shared with NewBrethren.
  def self.excluded_ids(user)
    ([ user.id ] + user.active_follows.pluck(:following_id) +
     user.suggestion_dismissals.pluck(:dismissed_user_id) +
     MessageBlock.where(blocker_id: user.id).pluck(:blocked_id) +
     MessageBlock.where(blocked_id: user.id).pluck(:blocker_id) +
     User.where(username: HOUSE).pluck(:id)).to_set
  end

  def initialize(user)
    @user = user
  end

  def call(limit)
    picks = []
    add = lambda do |person, reason|
      next if person.nil? || picks.size >= limit || picks.any? { |p| p.user.id == person.id } || excluded.include?(person.id)

      picks << Pick.new(user: person, reason: reason)
    end

    add.call(inviter, "Invited you")
    add.call(User.active.find_by(username: FOUNDER), "Founder of Brethreign")
    BrethrenSuggestions.for(@user, limit: limit).each { |s| add.call(s.user, s.reason) }
    busy = recent_breathers(limit * 2).map { |person| [ person, "Breathing this week" ] }
    quiet = quiet_members(limit * 2).map { |person| [ person, person.newcomer? ? "New to Brethreign" : "Say hello" ] }
    take_turns(busy, quiet).each { |person, reason| add.call(person, reason) }
    picks
  end

  private

  def inviter
    @user.invited_by_id && User.active.find_by(id: @user.invited_by_id)
  end

  # One from each list in turn, then whatever is left of the longer one.
  def take_turns(first, second)
    Array.new([ first.size, second.size ].max) { |i| [ first[i], second[i] ] }.flatten(1).compact
  end

  # Members who posted lately under their own name, with a photo, busiest first.
  def recent_breathers(count)
    ids = Post.published.where(published_at: RECENT.ago.., anonymous: [ false, nil ], page_id: nil)
              .where.not(user_id: excluded.to_a)
              .group(:user_id).order(Arel.sql("COUNT(*) DESC")).limit(count * 2).pluck(:user_id)
    people = with_photo(User.active.where(id: ids)).index_by(&:id)
    ids.filter_map { |id| people[id] }.first(count)
  end

  # Members with a photo and fewer than three followers who joined or were
  # around in the last two weeks, newest members first. Not under-18s.
  def quiet_members(count)
    since = QUIET_ACTIVE.ago
    around = User.where(created_at: since..).or(User.where(last_seen_at: since..))
    with_photo(User.active.quiet.merge(around).where.not(id: excluded.to_a))
      .merge(Profile.adults_or_unknown).order(created_at: :desc).limit(count).to_a
  end

  def with_photo(scope)
    scope.where.not(username: HOUSE).joins(profile: :avatar_attachment).includes(profile: { avatar_attachment: :blob })
  end

  def excluded
    @excluded ||= self.class.excluded_ids(@user)
  end
end
