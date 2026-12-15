# frozen_string_literal: true

# One person's place in a community: their role, what they have read, and
# how much they want to be alerted.
#
# Roles, from most to least able:
#   owner      everything, including deleting the community and naming admins
#   admin      runs it day to day: channels, members, invites, moderators
#   moderator  keeps order: pins, removes posts, posts in announcement channels
#   member     takes part
class CommunityMembership < ApplicationRecord
  RANK = { "owner" => 3, "admin" => 2, "moderator" => 1, "member" => 0 }.freeze
  ROLE_LABELS = { "owner" => "Owner", "admin" => "Admin", "moderator" => "Moderator", "member" => "Member" }.freeze
  NOTIFY_LABELS = {
    "everything" => [ "Everything", "Every new post, reply and mention" ],
    "mentions" => [ "Mentions and replies", "Only when you are mentioned or someone replies in your thread" ],
    "muted" => [ "Nothing", "No alerts from this community" ]
  }.freeze

  belongs_to :community, counter_cache: :members_count
  belongs_to :user

  enum :role, { member: 0, owner: 1, moderator: 2, admin: 3 }
  enum :notify, { everything: 0, mentions: 1, muted: 2 }, prefix: :notify

  validates :user_id, uniqueness: { scope: :community_id, message: "is already in this community" }

  # Owner first, then admins, moderators and members, each oldest first.
  scope :by_rank, -> { order(Arel.sql("CASE role WHEN 1 THEN 0 WHEN 3 THEN 1 WHEN 2 THEN 2 ELSE 3 END, community_memberships.created_at")) }

  def rank = RANK.fetch(role, 0)
  def role_label = ROLE_LABELS.fetch(role, "Member")
  # Runs the community: channels, members, invites.
  def leader? = owner? || admin?
  # Keeps order: pins, removes posts, posts where only leaders may.
  def staff? = leader? || moderator?

  def channel_muted?(channel) = channel.present? && muted_channel_ids.include?(channel.id)

  GENERAL = "general"

  def read_key(channel) = channel ? channel.id.to_s : GENERAL

  # Posts newer than this are unread for this member, in a channel or (nil)
  # in General. A member who has never opened the community starts with
  # nothing unread; nil means "not opened yet".
  def read_before(channel = nil)
    return unless last_read_at

    [ last_read_at, channel_reads[read_key(channel)]&.then { |t| Time.zone.parse(t) } ].compact.max
  end

  # Opening a channel (or General) reads that one. The first visit also sets
  # the line before which nothing counts as unread.
  def mark_read!(channel = nil)
    now = Time.current
    update_columns(last_read_at: last_read_at || now, last_seen_at: now, channel_reads: channel_reads.merge(read_key(channel) => now.iso8601(3)))
  end

  # { channel_id (nil for General) => count } of posts by others not yet read.
  def unread_counts
    return {} unless last_read_at

    community.visible_breaths(user).where.not(user_id: user_id).where("community_breaths.created_at > ?", last_read_at)
             .pluck(:channel_id, :created_at)
             .each_with_object(Hash.new(0)) do |(channel_id, at), counts|
      seen = channel_reads[channel_id ? channel_id.to_s : GENERAL]
      counts[channel_id] += 1 if seen.nil? || at > Time.zone.parse(seen)
    end
  end

  def unread_total = unread_counts.values.sum

  # When this member was last here: their last visit, else when they joined.
  def seen_at = last_seen_at || channel_reads.values.filter_map { |t| Time.zone.parse(t) }.max || last_read_at || created_at
  def introduced? = introduced_at.present?
  # Joined in the last two weeks and has not said hello yet.
  def owes_intro? = !introduced? && !owner? && created_at > 14.days.ago
end
