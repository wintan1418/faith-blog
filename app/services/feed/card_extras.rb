# frozen_string_literal: true

module Feed
  # The best reply under each breath and the faces praying for each prayer
  # request on one page of the feed: two queries for the whole page, not one
  # per card.
  class CardExtras
    def initialize(posts, viewer:)
      @posts = posts
      @viewer = viewer
    end

    # The best root reply per post (most liked, then oldest), by post id.
    def top_replies
      with_replies = posts.select { |p| p.comments_count.to_i.positive? }.map(&:id)
      return {} if with_replies.empty?

      best = Comment.visible_for(viewer).active.root_comments.where(post_id: with_replies)
                    .select("DISTINCT ON (comments.post_id) comments.*")
                    .reorder(Arel.sql("comments.post_id, comments.likes_count DESC, comments.created_at ASC"))
      Comment.from(best, :comments).includes(:post, :rich_text_content, user: { profile: { avatar_attachment: :blob } })
             .index_by(&:post_id)
    end

    # Up to three faces praying for each open prayer request, by post id.
    def praying_faces
      asks = posts.select(&:prayer_status_prayer_pending?).map(&:id)
      return {} if asks.empty?

      rows = PrayerIntercession.where(post_id: asks).where.not(user_id: viewer.blocked_user_ids)
                               .includes(user: { profile: { avatar_attachment: :blob } }).order(created_at: :desc)
      rows.group_by(&:post_id).transform_values { |list| list.first(3).map(&:user) }
    end

    private

    attr_reader :posts, :viewer
  end
end
