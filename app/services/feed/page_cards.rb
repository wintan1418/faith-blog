# frozen_string_literal: true

module Feed
  # The full cards for one page of feed entries (author, photos, likes,
  # tags…): a few queries for the page's 20 items, never for the whole
  # snapshot. Entries whose record has gone, or a repost of a breath the
  # viewer may no longer read, are dropped.
  class PageCards
    def initialize(entries, viewer:)
      @entries = entries
      @viewer = viewer
    end

    def items
      @items ||= entries.filter_map do |e|
        if e[:kind] == :bot
          bots[e[:id]] && FeedItem.from_bot_item(bots[e[:id]])
        elsif e[:kind] == :post
          posts[e[:id]] && FeedItem.from_post(posts[e[:id]])
        else
          reshares[e[:id]]&.post&.readable_by?(viewer) && FeedItem.from_reshare(reshares[e[:id]])
        end
      end
    end

    # The viewer's reactions to this page's Updates pieces, by piece id.
    def bot_reactions
      @bot_reactions ||= bot_ids.any? ? viewer.likes.where(likeable_type: "BotItem", likeable_id: bot_ids).index_by(&:likeable_id) : {}
    end

    private

    attr_reader :entries, :viewer

    def ids_of(kind)
      entries.filter_map { |e| e[:id] if e[:kind] == kind }
    end

    def bot_ids
      @bot_ids ||= ids_of(:bot)
    end

    def posts
      @posts ||= Post.includes(Post::CARD_INCLUDES).where(id: ids_of(:post)).index_by(&:id)
    end

    def reshares
      @reshares ||= Reshare.includes(:user, post: Post::CARD_INCLUDES).where(id: ids_of(:reshare)).index_by(&:id)
    end

    def bots
      @bots ||= bot_ids.any? ? BotItem.live.includes(:bot_source).where(id: bot_ids).index_by(&:id) : {}
    end
  end
end
