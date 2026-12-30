# frozen_string_literal: true

module Feed
  # A category chip's Updates pieces, set among its posts by time, newest
  # first (taking turns would starve a category with few posts, like Sports).
  # Tapping a chip is an explicit ask, so bots the member hid from their mix
  # still show here.
  class CategoryPieces
    # Updates pieces a category chip looks at (News alone brings in hundreds a day).
    BUFFER = 150

    def initialize(filter:, news_topic:, as_of:)
      @filter = filter
      @news_topic = news_topic
      @as_of = as_of
    end

    def merge(entries)
      pieces = latest
      return entries if pieces.blank?

      (entries + pieces.map { |id, at| { kind: :bot, id: id, at: at, author_id: "bot" } })
        .sort_by { |e| -e[:at].to_f }
    end

    private

    attr_reader :filter, :news_topic, :as_of

    # [id, published_at], newest first.
    def latest
      bots = FeedCategories.bots_for(filter)
      return [] if bots.empty?

      scope = BotItem.live.where(bot: bots, published_at: ..as_of)
      scope = scope.where(bot: "news", topic: news_topic) if news_topic
      scope.order(published_at: :desc, id: :desc).limit(BUFFER).pluck(:id, :published_at)
    end
  end
end
