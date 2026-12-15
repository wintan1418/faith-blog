# frozen_string_literal: true

# The leader's weekly pulse: how the community is doing and who may need a
# word. Private to the owner and admins. Everything here is a count or a
# list a leader could work out by scrolling; the pulse saves the scrolling.
class Community::Pulse
  QUIET_AFTER = 21.days
  UNCARRIED_AFTER = 2.days

  attr_reader :community

  def initialize(community)
    @community = community
  end

  def memberships = @memberships ||= community.community_memberships.includes(user: { profile: { avatar_attachment: :blob } }).to_a
  def week = (7.days.ago..)
  def last_week = (14.days.ago...7.days.ago)

  def joined = @joined ||= memberships.select { |m| m.created_at > 7.days.ago }.sort_by(&:created_at).reverse
  def messages_this_week = @messages_this_week ||= community.breaths.where(created_at: week, imported_name: nil).count
  def messages_last_week = @messages_last_week ||= community.breaths.where(created_at: last_week, imported_name: nil).count

  # People who wrote, replied or reacted this week.
  def active_ids
    @active_ids ||= (community.breaths.where(created_at: week, imported_name: nil).distinct.pluck(:user_id) +
                     CommunityReply.where(breath: community.breaths, created_at: week).distinct.pluck(:user_id)).to_set
  end

  def active_count = memberships.count { |m| active_ids.include?(m.user_id) }

  # Members who have not opened the community for three weeks, longest away
  # first. People who joined in that time are not counted as quiet.
  def quiet
    @quiet ||= memberships.reject(&:owner?).select { |m| m.created_at < QUIET_AFTER.ago && m.seen_at < QUIET_AFTER.ago }.sort_by(&:seen_at)
  end

  # New members who have not said hello yet.
  def silent_newcomers = @silent_newcomers ||= joined.reject { |m| m.introduced? || active_ids.include?(m.user_id) }

  # Requests on the prayer list that nobody has responded to after two days.
  def uncarried_prayers
    @uncarried_prayers ||= community.prayers.prayer_open.where(created_at: ...UNCARRIED_AFTER.ago)
                                    .where.not(id: CommunityPrayerAmen.select(:community_prayer_id)).includes(:user).order(:created_at).limit(10).to_a
  end

  # Must-read messages from the last month, with how many have seen each.
  def must_reads
    @must_reads ||= community.breaths.must_read.where(must_read_at: 30.days.ago..).includes(:acks, :channel, :user).order(must_read_at: :desc).limit(5).to_a
  end

  def open_asks = @open_asks ||= (community.workspace? ? community.asks.open_ones.where(created_at: ...3.days.ago).includes(:user).limit(5).to_a : [])
  def pending_requests = @pending_requests ||= community.join_requests.includes(:user).order(:created_at).to_a

  def next_event = @next_event ||= community.events.upcoming.includes(:rsvps).first

  # Anything a leader should act on this week?
  def needs_attention? = quiet.any? || silent_newcomers.any? || uncarried_prayers.any? || pending_requests.any?
end
