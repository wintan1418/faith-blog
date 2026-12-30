# frozen_string_literal: true

# The week's liveliest conversations: breaths from the last seven days that
# the most different people have replied to, each from a different author.
# Only breaths anyone may read: published, under the author's own name (not a
# Page, not anonymous), outside private rooms, by an active member with a
# public profile. Used by ConversationsNudge (the weekly inbox message) and
# the weekly digest email for members who have gone quiet.
#
# The candidates are the same for everyone, so their ids are cached for an
# hour; each viewer's list then drops their own breaths and people they've
# blocked (or who blocked them).
class ConversationsThisWeek
  WINDOW = 7.days
  MIN_PEOPLE = 2 # replies from at least this many different people
  CANDIDATES = 20
  LIMIT = 3
  CACHE_TTL = 1.hour

  def self.for(viewer, limit: LIMIT) = new(viewer).posts(limit: limit)

  def self.candidate_ids
    Rails.cache.fetch("conversations-this-week/v1", expires_in: CACHE_TTL) { rank_ids }
  rescue StandardError
    rank_ids
  end

  def self.rank_ids
    since = WINDOW.ago
    hidden_authors = Profile.where(public_profile: false).select(:user_id)
    people = Comment.where(deleted_at: nil, created_at: since..).where("comments.user_id <> posts.user_id")
    Post.published.personal.named
        .where(published_at: since..)
        .where("posts.room_id IS NULL OR posts.room_id IN (?)", Room.public_rooms.select(:id))
        .where(user_id: User.active.select(:id)).where.not(user_id: hidden_authors)
        .where.not(id: GratitudeEntry.post_ids)
        .joins(:comments).merge(people)
        .group("posts.id")
        .having("COUNT(DISTINCT comments.user_id) >= ?", MIN_PEOPLE)
        .order(Arel.sql("COUNT(DISTINCT comments.user_id) DESC, posts.published_at DESC"))
        .limit(CANDIDATES)
        .pluck(:id)
  end

  def initialize(viewer)
    @viewer = viewer
  end

  def posts(limit: LIMIT)
    ids = self.class.candidate_ids
    return [] if ids.empty? || @viewer.nil?

    order = ids.each_with_index.to_h
    found = Post.published.where(id: ids).where.not(user_id: [ @viewer.id ] + @viewer.blocked_user_ids)
                .includes(:rich_text_content, :user).to_a
                .sort_by { |post| order[post.id] }
    found.uniq(&:user_id).first(limit)
  rescue StandardError => e
    Rails.logger.warn("[conversations-this-week] #{e.class}: #{e.message}")
    []
  end
end
