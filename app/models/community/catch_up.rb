# frozen_string_literal: true

# "You missed 84 messages. Here are the things that matter."
#
# For one member, picks out of everything unread what they should not miss,
# most important first: messages marked must-read, messages that mention
# them, polls waiting for their vote, new events, and the conversations
# everyone else joined in. No guessing at meaning: each pick is there for a
# reason the member can see.
class Community::CatchUp
  Item = Struct.new(:kind, :reason, :breath, :event, keyword_init: true)

  LIMIT = 5
  # Fewer unread messages than this and there is nothing to summarise.
  WORTH_IT = 10

  attr_reader :membership, :community, :user

  def initialize(membership, unread: nil)
    @membership = membership
    @community = membership.community
    @user = membership.user
    @unread = unread
  end

  def unread_total = @unread_total ||= (@unread || membership.unread_counts).values.sum
  def worth_it? = unread_total >= WORTH_IT
  def since = membership.last_read_at

  def items
    @items ||= begin
      picks = must_reads + mentions + polls + events + busiest
      picks.uniq { |item| item.breath&.id || [ :event, item.event.id ] }.first(LIMIT)
    end
  end

  private

  # Unread messages by other people, in channels this member can see.
  def unread
    @unread_breaths ||= begin
      counts = membership.channel_reads
      community.visible_breaths(user).where.not(user_id: user.id).where("community_breaths.created_at > ?", since || Time.current)
               .includes(:channel, :acks, :reactions, :replies, { poll: %i[options votes] }, { user: :profile })
               .order(created_at: :desc).limit(500).to_a.select do |breath|
        seen = counts[breath.channel_id ? breath.channel_id.to_s : CommunityMembership::GENERAL]
        seen.nil? || breath.created_at > Time.zone.parse(seen)
      end
    end
  end

  # Must-reads count whenever they were written, until this member taps Seen.
  def must_reads
    community.visible_breaths(user).must_read.where.not(user_id: user.id)
             .where.not(id: CommunityAck.where(user_id: user.id).select(:community_breath_id))
             .includes(:channel, :acks, { user: :profile }).order(must_read_at: :desc).limit(3)
             .map { |breath| Item.new(kind: :must_read, reason: "Marked must-read", breath: breath) }
  end

  def mentions
    handle = /(?<![\w@])@#{Regexp.escape(user.username)}(?!\w)/i
    unread.select { |breath| breath.body.to_s.match?(handle) || breath.replies.any? { |r| r.body.to_s.match?(handle) } }
          .first(2).map { |breath| Item.new(kind: :mention, reason: "You were mentioned", breath: breath) }
  end

  def polls
    unread.select { |breath| breath.poll && !breath.poll.closed? && breath.poll.votes.none? { |v| v.user_id == user.id } }
          .first(1).map { |breath| Item.new(kind: :poll, reason: "A poll is waiting for your vote", breath: breath) }
  end

  def events
    return [] unless since

    community.events.upcoming.where(created_at: since..).where.not(user_id: user.id).includes(:rsvps).limit(2)
             .reject { |event| event.answer_of(user) }
             .map { |event| Item.new(kind: :event, reason: "New on the calendar", event: event) }
  end

  # The conversations people joined in: replies count double a reaction.
  def busiest
    unread.map { |breath| [ breath, (breath.replies.size * 2) + breath.reactions.size ] }
          .select { |_, heat| heat >= 2 }.sort_by { |_, heat| -heat }.first(LIMIT)
          .map { |breath, _| Item.new(kind: :busy, reason: "#{breath.replies.size} #{'reply'.pluralize(breath.replies.size)} · #{breath.reactions.size} #{'reaction'.pluralize(breath.reactions.size)}", breath: breath) }
  end
end
