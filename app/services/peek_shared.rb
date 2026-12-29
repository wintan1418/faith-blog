# frozen_string_literal: true

# The back of the profile card ("What we share"): a few true things two
# members have in common, worked out from what they really did. Nothing is
# guessed; a thing that isn't true is simply left out.
#
#   PeekShared.between(viewer, user).items
#   # => [#<Item kind: :community, before: "You're both in ", strong: "Wintech", after: "">, ...]
#
# Each item is a short sentence in three parts so the view can bold the
# middle. Most telling first: communities, rooms, games, 21 Days Together,
# prayer, then place. At most LIMIT.
class PeekShared
  LIMIT = 4

  Item = Data.define(:kind, :before, :strong, :after)

  def self.between(viewer, user) = new(viewer, user)

  def initialize(viewer, user)
    @viewer = viewer
    @user = user
  end

  def items
    @items ||= begin
      return [] if @viewer.nil? || @user.nil? || @viewer.id == @user.id

      [ community, room, game, together, prayer, place ].compact.first(LIMIT)
    end
  end

  def any? = items.any?

  private

  def community
    ids = CommunityMembership.where(user_id: @viewer.id).select(:community_id)
    shared = Community.where(id: CommunityMembership.where(user_id: @user.id, community_id: ids).select(:community_id))
    both_in(shared.order(:name).pluck(:name), "community", "communities")
  end

  def room
    ids = RoomMembership.where(user_id: @viewer.id).select(:room_id)
    shared = Room.where(id: RoomMembership.where(user_id: @user.id, room_id: ids).select(:room_id))
    both_in(shared.order(:position, :name).pluck(:name), "room", "rooms")
  end

  def both_in(names, one, many)
    return if names.empty?

    others = names.size - 1
    after = others.positive? ? " and #{others} more #{others == 1 ? one : many}" : ""
    Item.new(kind: one.to_sym, before: "You're both in ", strong: names.first, after: after)
  end

  # A live match against each other this week beats both playing the same
  # game on their own.
  def game
    week = Time.current.beginning_of_week
    duel = QuizDuel.finished.where(created_at: week..)
                   .where("(host_id = :a AND guest_id = :b) OR (host_id = :b AND guest_id = :a)", a: @viewer.id, b: @user.id)
                   .order(created_at: :desc).first
    return Item.new(kind: :game, before: "You played ", strong: duel.game_name, after: " together this week") if duel

    kinds = GameAttempt.this_week.where(user_id: @viewer.id).distinct.pluck(:kind) &
            GameAttempt.this_week.where(user_id: @user.id).distinct.pluck(:kind)
    return if kinds.empty?

    Item.new(kind: :game, before: "You both played ", strong: game_name(kinds.first), after: " this week")
  end

  def game_name(kind)
    QuizDuel::Games::ALL[kind.to_s]&.name || kind.to_s.humanize.titleize
  end

  # Both doing 21 Days Together; the same day when they're level.
  def together
    days = TogetherDay.where(year: Together::YEAR, user_id: [ @viewer.id, @user.id ]).group(:user_id).maximum(:day)
    return unless days.size == 2

    mine, theirs = days.values_at(@viewer.id, @user.id)
    if mine == theirs
      Item.new(kind: :together, before: "You're both on ", strong: "Day #{mine}", after: " of 21 Days Together")
    else
      Item.new(kind: :together, before: "You're both doing ", strong: "21 Days Together", after: "")
    end
  end

  # The same prayer request, prayed for by both this week. Only someone
  # else's request, and an anonymous one never names its author.
  def prayer
    week = Time.current.beginning_of_week
    mine = PrayerIntercession.where(user_id: @viewer.id, created_at: week..).select(:post_id)
    post = Post.published
               .where(id: PrayerIntercession.where(user_id: @user.id, created_at: week.., post_id: mine).select(:post_id))
               .where.not(user_id: [ @viewer.id, @user.id ])
               .includes(:user).order(published_at: :desc).first
    return unless post

    whose = post.anonymous? || post.user.nil? ? "the same request" : "#{post.user.display_name}'s request"
    Item.new(kind: :prayer, before: "You both prayed for ", strong: whose, after: " this week")
  end

  # The same town, or else the same country, only where the other member
  # lets the viewer see it.
  def place
    mine = @viewer.profile
    theirs = @user.profile
    return unless mine && theirs

    if mine.city_id.present? && mine.city_id == theirs.city_id && theirs.city_visible_to?(@viewer)
      return Item.new(kind: :place, before: "You're both in ", strong: theirs.city.name, after: "")
    end
    return unless mine.country_code.present? && mine.country_code == theirs.country_code && theirs.country_visible_to?(@viewer)

    Item.new(kind: :place, before: "You're both in ", strong: theirs.country_name, after: "")
  end
end
