# frozen_string_literal: true

# One member's year on Brethreign, for the Year One story (WrappedController).
# Every number here is counted from what they did; nothing is estimated.
# Anonymous breaths never count, so nothing on the story or the share card
# can point back to them.
#
#   recap = YearRecap.new(user, 2026)
#   recap.breaths          # => 573
#   recap.prayed_by        # => 22 people who prayed over their prayer requests
#   recap.breath_type.name # => "The Gatherer"
class YearRecap
  CACHE_FOR = 10.minutes

  attr_reader :user, :year

  def self.for(user, year = Wrapped.year)
    new(user, year)
  end

  def initialize(user, year)
    @user = user
    @year = year
  end

  def range = Time.zone.local(year, 1, 1)..Time.zone.local(year, 12, 31).end_of_day
  def days = range.first.to_date..range.last.to_date

  def stats
    @stats ||= Rails.cache.fetch([ "year-recap", year, user.id ], expires_in: CACHE_FOR) { count }
  end

  Stats::FIELDS.each { |field| define_method(field) { stats.public_send(field) } }

  def first_breath = stats.first_breath

  def breath_type = BreathType.for(stats)

  def verses = VerseSuggestions.new(user, range).top(3)

  # The people they talked with most this year, for "Who carried you?":
  # connections only, since only they can be messaged.
  def thank_candidates(limit = 5)
    partner_ids = Message.joins(conversation: :conversation_participants)
                         .where(sender_id: user.id, created_at: range, deleted_at: nil)
                         .where.not(conversation_participants: { user_id: user.id })
                         .group("conversation_participants.user_id")
                         .order(Arel.sql("count(*) desc")).limit(limit * 3)
                         .pluck("conversation_participants.user_id")
    connected = user.connection_ids.to_set
    ids = partner_ids.select { |id| connected.include?(id) }.first(limit)
    User.where(id: ids).includes(profile: { avatar_attachment: :blob }).index_by(&:id).values_at(*ids).compact
  end

  # True when there is enough of a year to tell: a breath, a prayer or a reply.
  def worth_telling? = breaths.positive? || prayed_for_others.positive? || replies.positive?

  private

  def count
    posts = user.posts.published.personal.named.where(published_at: range)
    prayers = user.posts.prayer_requests.named.where(created_at: range)
    intercessions = PrayerIntercession.where(post_id: prayers.select(:id)).where.not(user_id: user.id)
    reactions = Like.where(likeable_type: "Post", likeable_id: posts.select(:id)).where.not(user_id: user.id)

    Stats.new(
      breaths: posts.count,
      first_breath: FirstBreath.from(posts.order(:published_at).first),
      reactions: reactions.count,
      reacted_by: reactions.distinct.count(:user_id),
      reactions_given: Like.where(user_id: user.id, created_at: range).count,
      prayer_requests: prayers.count,
      answered: prayers.where(prayer_status: :prayer_answered).count,
      prayers_received: intercessions.count,
      prayed_by: intercessions.distinct.count(:user_id),
      prayer_countries: Profile.where(user_id: intercessions.select(:user_id)).where.not(country_code: [ nil, "" ]).distinct.count(:country_code),
      prayed_for_others: PrayerIntercession.where(user_id: user.id, created_at: range).count,
      replies: Comment.where(user_id: user.id, created_at: range).count,
      messages: Message.where(sender_id: user.id, created_at: range, deleted_at: nil).count,
      gratitude: GratitudeEntry.where(user_id: user.id, year: year).count,
      bible_days: BibleReadingDay.where(user_id: user.id, read_on: days).count,
      longest_bible_run: user.bible_habit&.longest_streak.to_i,
      games: GameAttempt.where(user_id: user.id, played_at: range).count,
      seeds: user.seed_events.where(created_at: range).sum(:points),
      rank: user.seeds_rank&.name
    )
  end
end
