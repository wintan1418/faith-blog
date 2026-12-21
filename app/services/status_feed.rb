# frozen_string_literal: true

# Who has a status for this member right now, in strip order: their own first,
# then people with something unseen (close friends first, then newest), then
# the rest. Muted people are left out (muted_count says how many). Also the
# prayer requests waiting for this member's prayer. A few queries in all,
# however many statuses there are.
class StatusFeed
  MAX_AUTHORS = 40

  Author = Data.define(:user, :statuses, :unseen, :close) do
    def latest_at = statuses.last.created_at
    def username = user.username
  end

  def initialize(viewer)
    @viewer = viewer
  end

  def authors
    @authors ||= build_authors
  end

  def any? = authors.any?
  def mine = authors.find { |a| a.user.id == @viewer.id }
  def others = authors.reject { |a| a.user.id == @viewer.id }

  # The authors to step through when opening `username`'s status: that person
  # first, then everyone after them in the strip, then the ones before
  # (your own statuses only come up when you open them).
  def queue_from(username)
    start = authors.index { |a| a.username.casecmp?(username.to_s) }
    return [] unless start

    return [ authors[start] ] if authors[start].user.id == @viewer.id

    (authors[start..] + authors[0...start]).reject { |a| a.user.id == @viewer.id }
  end

  # People whose status you've muted and who have one up now.
  def muted_count
    @muted_count ||= Status.visible_to(@viewer).where(user_id: muted_ids).distinct.count(:user_id)
  end

  # Others' "Pray for me" statuses you haven't prayed for yet, newest first.
  def prayer_requests
    @prayer_requests ||= begin
      asks = others.flat_map(&:statuses).select(&:prayer_request?)
      prayed = StatusReaction.where(user_id: @viewer.id, status_id: asks.map(&:id), kind: "prayed").pluck(:status_id).to_set
      asks.reject { |s| prayed.include?(s.id) }.sort_by { |s| -s.created_at.to_f }
    end
  end

  def seen_ids
    @seen_ids ||= StatusView.where(viewer_id: @viewer.id, status_id: visible.map(&:id)).pluck(:status_id).to_set
  end

  private

  def muted_ids = StatusMute.where(user_id: @viewer.id).select(:muted_id)

  def visible
    @visible ||= begin
      Status.visible_to(@viewer)
            .where("statuses.user_id = ? OR statuses.user_id NOT IN (?)", @viewer.id, muted_ids)
            .includes(:community, :shareable, :reshared_from, image_attachment: :blob, user: { profile: { avatar_attachment: :blob } })
            .order(:created_at)
            .to_a
    end
  end

  def build_authors
    grouped = visible.group_by(&:user)
    close_ids = CloseFriendship.where(user_id: @viewer.id).pluck(:friend_id).to_set
    list = grouped.map do |user, statuses|
      unseen = user.id != @viewer.id && statuses.any? { |s| seen_ids.exclude?(s.id) }
      Author.new(user: user, statuses: statuses, unseen: unseen, close: close_ids.include?(user.id))
    end
    mine, rest = list.partition { |a| a.user.id == @viewer.id }
    rest = rest.sort_by { |a| [ a.unseen ? 0 : 1, a.unseen && a.close ? 0 : 1, -a.latest_at.to_f ] }
    (mine + rest).first(MAX_AUTHORS)
  end
end
