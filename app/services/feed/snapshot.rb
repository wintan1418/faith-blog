# frozen_string_literal: true

module Feed
  # One visit's feed, cut at `as_of` (the time page one was built), worked out
  # from ids and times only (tiny queries); Feed::PageCards then loads full
  # cards for just the page on screen.
  #
  # Every page of one visit is cut from the same snapshot and mixed with the
  # same seed, so paging never repeats or skips a card even while new posts
  # arrive; those wait for the New posts pill. FeedMix spreads out runs from
  # one author.
  class Snapshot
    # How many recent posts/reposts the feed looks at (ids and times only). Wide
    # enough that a burst from one author can be spread out among other members.
    POSTS_BUFFER    = 200
    RESHARES_BUFFER = 60

    attr_reader :viewer, :as_of

    def initialize(viewer:, as_of:)
      @viewer = viewer
      @as_of = as_of
    end

    # Newest first with busy authors spread out; posts newer than
    # `fresh_after` (the last visit) come first.
    def mix(posts, reshares: nil, fresh_after: nil)
      FeedMix.call(entries(posts, reshares), seed: seed, fresh_after: fresh_after, keep_order: false)
    end

    # The scope's own order (Trending ranks by engagement), kept as it is.
    def in_order(posts)
      FeedMix.call(entries(posts, nil), seed: seed, fresh_after: nil, keep_order: true)
    end

    private

    def seed
      "#{viewer.id}:#{as_of.to_date}"
    end

    def entries(posts, reshares)
      # Nothing from people you've blocked (or who blocked you), nor their reposts.
      # Anonymous breaths stay: leaving one out because of a block would tell
      # the blocker who wrote it (Post.without_blocked_authors).
      if (blocked = viewer.blocked_user_ids).any?
        posts = posts.without_blocked_authors(blocked)
        reshares = reshares.where.not(user_id: blocked).where.not(post_id: Post.named.where(user_id: blocked).select(:id)) if reshares
      end
      list = post_entries(posts)
      list += reshare_entries(reshares) if reshares
      list
    end

    # A Page's post is the Page speaking: it takes turns as the Page, not as the member who runs it
    # (otherwise every bot Page and the official Page share one founder's turns and sink).
    # A member's breath nobody has answered in its first two days is "waiting":
    # FeedMix lifts it so it gets seen and replied to (never the viewer's own).
    def post_entries(posts)
      # Nothing from private rooms the viewer isn't in.
      posts = posts.in_rooms_visible_to(viewer).where(published_at: ..as_of)
      waiting_since = UnansweredBreaths::WINDOW.ago
      posts.limit(POSTS_BUFFER)
           .pluck(:id, :published_at, :created_at, :user_id, :page_id, :series_id, :series_position, :comments_count)
           .map do |id, published_at, created_at, user_id, page_id, series_id, part, comments|
             at = published_at || created_at
             { kind: :post, id: id, at: at, author_id: FeedMix.author_key(user_id, page_id),
               series_id: series_id, part: part,
               waiting: page_id.nil? && comments.zero? && user_id != viewer.id && at > waiting_since }
           end
    end

    # A repost is grouped with the author of the post it shares: that's whose words fill the card.
    # Only reposts of breaths the viewer may read (not drafted, archived, held, or in a closed room).
    def reshare_entries(reshares)
      reshares.where(created_at: ..as_of).joins(:post)
              .merge(Post.published.in_rooms_visible_to(viewer)).limit(RESHARES_BUFFER)
              .pluck("reshares.id", "reshares.created_at", "posts.user_id")
              .map { |id, at, user_id| { kind: :reshare, id: id, at: at, author_id: user_id } }
    end
  end
end
