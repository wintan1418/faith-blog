# frozen_string_literal: true

# Who has a status for this member right now, in strip order: their own first,
# then people with something unseen (newest first), then the rest. Muted
# people are left out. A few queries in all, however many statuses there are.
class StatusFeed
  MAX_AUTHORS = 40

  Author = Data.define(:user, :statuses, :unseen) do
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

  def seen_ids
    @seen_ids ||= StatusView.where(viewer_id: @viewer.id, status_id: visible.map(&:id)).pluck(:status_id).to_set
  end

  private

  def visible
    @visible ||= begin
      muted = StatusMute.where(user_id: @viewer.id).select(:muted_id)
      Status.visible_to(@viewer)
            .where("statuses.user_id = ? OR statuses.user_id NOT IN (?)", @viewer.id, muted)
            .includes(:community, :shareable, :reshared_from, image_attachment: :blob, user: { profile: { avatar_attachment: :blob } })
            .order(:created_at)
            .to_a
    end
  end

  def build_authors
    grouped = visible.group_by(&:user)
    list = grouped.map do |user, statuses|
      unseen = user.id != @viewer.id && statuses.any? { |s| seen_ids.exclude?(s.id) }
      Author.new(user: user, statuses: statuses, unseen: unseen)
    end
    mine, rest = list.partition { |a| a.user.id == @viewer.id }
    rest = rest.sort_by { |a| [ a.unseen ? 0 : 1, -a.latest_at.to_f ] }
    (mine + rest).first(MAX_AUTHORS)
  end
end
