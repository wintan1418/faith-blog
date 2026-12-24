# frozen_string_literal: true

# The calm digest under "You're all caught up": a few breaths from today
# worth not missing, so the feed has a natural stopping point.
#
# First choice is what your network loved: breaths from the last day that
# people you follow reacted to, most-loved first. If that comes up short,
# the rest are the most-loved breaths on Brethreign today, and the card says
# so ("Suggested"). Anonymous breaths, your own, ones already on screen,
# people you've blocked and rooms you can't see are left out.
class CalmDigest
  LIMIT = 3
  WINDOW = 24.hours

  Result = Data.define(:network, :suggested) do
    def empty? = network.empty? && suggested.empty?
    def any? = !empty?
  end

  def self.for(viewer, exclude_ids: [], limit: LIMIT) = new(viewer, exclude_ids:).result(limit:)

  def initialize(viewer, exclude_ids: [])
    @viewer = viewer
    @exclude_ids = Array(exclude_ids).compact
  end

  def result(limit: LIMIT)
    return Result.new(network: [], suggested: []) unless @viewer

    network = network_posts(limit)
    suggested = network.size < limit ? suggested_posts(limit - network.size, network.map(&:id)) : []
    Result.new(network:, suggested:)
  rescue StandardError => e
    Rails.logger.warn("[calm-digest] #{e.class}: #{e.message}")
    Result.new(network: [], suggested: [])
  end

  private

  def network_posts(limit)
    following_ids = @viewer.following.pluck(:id)
    return [] if following_ids.empty?

    loved = Like.where(likeable_type: "Post", user_id: following_ids, created_at: WINDOW.ago..)
                .group(:likeable_id).order(Arel.sql("COUNT(*) DESC"), likeable_id: :desc)
                .limit(40).pluck(:likeable_id)
    return [] if loved.empty?

    posts = candidates.where(id: loved, published_at: 3.days.ago..).index_by(&:id)
    loved.filter_map { |id| posts[id] }.first(limit)
  end

  def suggested_posts(limit, taken_ids)
    candidates.where(published_at: WINDOW.ago..).where("posts.likes_count > 0")
              .where.not(id: taken_ids)
              .order(likes_count: :desc, comments_count: :desc, published_at: :desc)
              .limit(limit).to_a
  end

  def candidates
    Post.published.named
        .where.not(user_id: @viewer.id)
        .where.not(id: @exclude_ids)
        .where.not(id: GratitudeEntry.post_ids)
        .in_rooms_visible_to(@viewer)
        .without_blocked_authors(@viewer.blocked_user_ids)
        .includes(:rich_text_content, :page, user: { profile: { avatar_attachment: :blob } })
  end
end
