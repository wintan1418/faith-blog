# frozen_string_literal: true

# "Find your people": the first people a new member should follow, so their
# feed fills with people and not just the house Pages. Of members who joined
# in late Nov to early Dec 2026, only 6% followed three or more people, and
# most never came back after their first week.
#
# In order: whoever invited them, the founder, the best "Brethren you may
# know" matches, then members who have been breathing lately (with a photo).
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

  def self.wanted?(user)
    user.present? && !user.card_dismissed?(DISMISS_KEY) && user.active_follows.count < ENOUGH
  end

  def self.for(user, limit: 8) = new(user).call(limit)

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
    recent_breathers(limit * 2).each { |person| add.call(person, "Breathing this week") }
    picks
  end

  private

  def inviter
    @user.invited_by_id && User.active.find_by(id: @user.invited_by_id)
  end

  # Members who posted lately under their own name, with a photo, busiest first.
  def recent_breathers(count)
    ids = Post.published.where(published_at: RECENT.ago.., anonymous: [ false, nil ], page_id: nil)
              .where.not(user_id: excluded.to_a)
              .group(:user_id).order(Arel.sql("COUNT(*) DESC")).limit(count * 2).pluck(:user_id)
    people = User.active.where(id: ids).where.not(username: HOUSE)
                 .joins(profile: :avatar_attachment).includes(profile: { avatar_attachment: :blob }).index_by(&:id)
    ids.filter_map { |id| people[id] }.first(count)
  end

  def excluded
    @excluded ||= ([ @user.id ] + @user.active_follows.pluck(:following_id) +
                   @user.suggestion_dismissals.pluck(:dismissed_user_id) +
                   MessageBlock.where(blocker_id: @user.id).pluck(:blocked_id) +
                   MessageBlock.where(blocked_id: @user.id).pluck(:blocker_id) +
                   User.where(username: HOUSE).pluck(:id)).to_set
  end
end
