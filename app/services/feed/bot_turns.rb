# frozen_string_literal: true

module Feed
  # Updates pieces mixed into the main feed, taking turns so it never feels
  # like one bot: members' breaths first, then one piece after every 2 or 3
  # breaths. Pieces come newest first per turn, from this visit's snapshot,
  # minus bots the member hid.
  class BotTurns
    # Health, music and fitness lead, then work, food, tech news, tech
    # learning, a film pick and a free course. Each entry: bot (and topic), and
    # how far back it may reach.
    TURNS = [
      { bot: "health", fresh: 7.days },
      { bot: "music", fresh: 7.days },
      { bot: "fitness", fresh: 7.days },
      { bot: "work", fresh: 3.days },
      { bot: "food", fresh: 14.days },
      { bot: "news", topic: "tech", fresh: 2.days },
      { bot: "tech", fresh: 7.days },
      { bot: "screen", fresh: 30.days },
      { bot: "courses", fresh: 14.days }
    ].freeze
    # Breaths between pieces, repeating: 2, then 3, then 2, then 3…
    # Members' breaths always lead the feed.
    GAPS = [ 2, 3 ].freeze

    def initialize(viewer:, filter:, as_of:)
      @viewer = viewer
      @filter = filter
      @as_of = as_of
    end

    def interleave(entries)
      lists = piece_lists
      return entries unless lists

      queues = lists.map { |list| list.map { |id, at| { kind: :bot, id: id, at: at, author_id: "bot" } } }
      return entries if queues.all?(&:empty?)

      take_turns(entries, queues)
    end

    private

    attr_reader :viewer, :filter, :as_of

    # The bots that take turns. With a saved mix: only bots in the picked
    # categories, plus Sports and all the News when those are picked (they
    # aren't in the everyday turns).
    def turns
      turns = TURNS.reject { |t| viewer.hidden_bots.include?(t[:bot]) }
      return turns if filter.blank?

      wanted = FeedCategories.bots_for(filter) - viewer.hidden_bots
      turns = turns.select { |t| wanted.include?(t[:bot]) }
      turns = turns.reject { |t| t[:bot] == "news" } + [ { bot: "news", fresh: 2.days } ] if wanted.include?("news")
      turns += [ { bot: "sports", fresh: 2.days } ] if wanted.include?("sports")
      turns
    end

    # [id, published_at] lists, one per turn, or nil when no bot takes a turn.
    def piece_lists
      taking_turns = turns
      return if taking_turns.empty?

      per_turn = Snapshot::POSTS_BUFFER / GAPS.min / taking_turns.size + 1
      taking_turns.map do |t|
        scope = BotItem.live.where(bot: t[:bot], published_at: (as_of - t[:fresh])..as_of)
        scope = scope.where(topic: t[:topic]) if t[:topic]
        scope.order(published_at: :desc, id: :desc).limit(per_turn).pluck(:id, :published_at)
      end
    end

    def take_turns(entries, queues)
      out = []
      turn = 0
      gap_index = 0
      rest = entries.dup
      until rest.empty?
        gap = GAPS[gap_index % GAPS.size]
        slice = rest.shift(gap)
        out.concat(slice)
        break if slice.size < gap

        piece = nil
        queues.size.times do
          piece = queues[turn % queues.size].shift
          turn += 1
          break if piece
        end
        out << piece if piece
        gap_index += 1
      end
      out
    end
  end
end
