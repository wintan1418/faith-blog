# frozen_string_literal: true

require "test_helper"

# Pages take turns in the feed as themselves: a founder who runs several bot
# Pages and posts a lot personally doesn't bury the Pages' posts.
class FeedPageTurnsTest < ActiveSupport::TestCase
  test "a Page's post takes its own turn, not its runner's" do
    assert_equal "page-7", FeedMix.author_key(1, 7)
    assert_equal 1, FeedMix.author_key(1, nil)
  end

  test "a busy founder's personal posts don't push a Page's post down" do
    now = Time.current
    founder = 6.times.map { |i| { kind: :post, id: 1 + i, at: now - (i + 1).minutes, author_id: FeedMix.author_key(1, nil) } }
    bot = { kind: :post, id: 99, at: now - 7.minutes, author_id: FeedMix.author_key(1, 9) }
    others = 12.times.map { |i| { kind: :post, id: 200 + i, at: now - (8 + i).minutes, author_id: 100 + i } }

    order = FeedMix.call(founder + [ bot ] + others, seed: "t", keep_order: true).map { |e| e[:id] }
    same_author = FeedMix.call(founder + [ bot.merge(author_id: 1) ] + others, seed: "t", keep_order: true).map { |e| e[:id] }

    assert_operator order.index(99), :<, same_author.index(99)
    assert_operator order.index(99), :<, 6
  end
end
