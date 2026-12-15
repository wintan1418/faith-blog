# frozen_string_literal: true

# "Be the first to reply": recent live breaths nobody has answered yet, for
# the strip a little way down the feed. Breaths at least two hours old and at
# most two days old, with no comments, oldest first, first breaths ahead.
#
# The candidates are the same for everyone, so their ids are cached for a
# couple of minutes; each viewer's list then drops their own breaths, people
# they've blocked and rooms they can't see, and re-checks that nobody has
# replied since, in one query.
class UnansweredBreaths
  LIMIT = 6
  CANDIDATES = 40
  WINDOW = 48.hours
  CACHE_TTL = 2.minutes

  def self.for(viewer, limit: LIMIT) = new(viewer).posts(limit: limit)

  def initialize(viewer)
    @viewer = viewer
  end

  def posts(limit: LIMIT)
    ids = candidate_ids
    return [] if ids.empty? || @viewer.nil?

    Post.published.where(id: ids, comments_count: 0)
        .where.not(user_id: @viewer.id)
        .in_rooms_visible_to(@viewer)
        .without_blocked_authors(@viewer.blocked_user_ids)
        .includes(:rich_text_content, user: { profile: { avatar_attachment: :blob } })
        .order(first_breath: :desc, published_at: :asc)
        .limit(limit)
        .to_a
  rescue StandardError => e
    Rails.logger.warn("[unanswered-breaths] #{e.class}: #{e.message}")
    []
  end

  def candidate_ids
    Rails.cache.fetch("unanswered-breaths/v1", expires_in: CACHE_TTL) { self.class.candidate_ids }
  rescue StandardError
    self.class.candidate_ids
  end

  def self.candidate_ids
    now = Time.current
    Post.published.personal.where(comments_count: 0)
        .where(published_at: (now - WINDOW)..(now - Seeds::WAITING_FOR_REPLY))
        .where.not(id: GratitudeEntry.post_ids) # a day's thanks is read on /grateful, not waiting on a reply
        .order(first_breath: :desc, published_at: :asc)
        .limit(CANDIDATES)
        .pluck(:id)
  end
end
