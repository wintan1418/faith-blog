# frozen_string_literal: true

require "test_helper"

class FeedMixTest < ActiveSupport::TestCase
  def entry(id, author, minutes_ago, kind: :post)
    { kind: kind, id: id, at: Time.zone.parse("2026-11-22 12:00") - minutes_ago.minutes, author_id: author }
  end

  def longest_run(entries)
    entries.chunk_while { |a, b| a[:author_id] == b[:author_id] }.map(&:size).max
  end

  test "a burst from one author is spread out: never more than 2 in a row while others are left" do
    burst  = (1..50).map { |i| entry(i, :wintan, i) }            # 50 in the last hour
    others = (1..30).map { |i| entry(100 + i, "m#{i % 6}", 60 + i * 20) }
    mixed = FeedMix.call(burst + others, seed: "7:2026-11-22")

    assert_equal (burst + others).map { |e| e[:id] }.sort, mixed.map { |e| e[:id] }.sort, "nothing lost or doubled"
    first_with_others = mixed.first(40)
    assert_operator longest_run(first_with_others), :<=, 2
    first_with_others.each_cons(10) do |window|
      assert_operator window.count { |e| e[:author_id] == :wintan }, :<=, 3
    end
  end

  test "when only one author is left, their posts still all appear" do
    mixed = FeedMix.call((1..5).map { |i| entry(i, :solo, i) }, seed: "x")
    assert_equal 5, mixed.size
  end

  test "the same seed gives the same order; still broadly newest first" do
    entries = (1..40).map { |i| entry(i, "a#{i % 7}", i * 30) }
    one = FeedMix.call(entries, seed: "3:2026-11-22")
    assert_equal one, FeedMix.call(entries.shuffle, seed: "3:2026-11-22")
    # The light shuffle moves a card by less than an hour's worth of posts here.
    one.each_with_index { |e, i| assert_operator (e[:id] - (i + 1)).abs, :<=, 3 }
  end

  test "posts since the last visit come before older ones" do
    entries = (1..6).map { |i| entry(i, "a#{i}", i * 10) }
    mixed = FeedMix.call(entries, seed: "s", fresh_after: entries[2][:at] - 1)
    assert_equal [ 1, 2, 3 ], mixed.first(3).map { |e| e[:id] }.sort
  end

  test "keep_order keeps a ranked list but still breaks long runs" do
    ranked = [ entry(1, :a, 5), entry(2, :a, 1), entry(3, :a, 9), entry(4, :b, 2) ]
    assert_equal [ 1, 2, 4, 3 ], FeedMix.call(ranked, seed: "s", keep_order: true).map { |e| e[:id] }
  end

  # ── A chain posted in one go reads in part order ──

  def part(id, number, at:, author: 1, series: 9)
    { kind: :post, id: id, at: at, author_id: author, series_id: series, part: number }
  end

  test "parts of a series posted together appear in part order, in the places the mix gave them" do
    now = Time.utc(2026, 12, 10, 19, 0)
    chain = (1..12).map { |n| part(100 + n, n, at: now + n.seconds) }
    others = (1..40).map { |i| { kind: :post, id: 500 + i, at: now - i.minutes, author_id: 50 + i } }

    plain = FeedMix.call((chain + others).map { |e| e.except(:series_id, :part) }, seed: "viewer:day")
    mixed = FeedMix.call(chain + others, seed: "viewer:day")

    assert_equal (1..12).to_a, mixed.select { |e| e[:series_id] }.map { |e| e[:part] }, "part 1 first, then 2, 3..."
    assert_equal plain.each_index.select { |i| plain[i][:author_id] == 1 }, mixed.each_index.select { |i| mixed[i][:series_id] },
                 "the chain keeps the same places in the feed"
    assert_equal plain.reject { |e| e[:author_id] == 1 }.map { |e| e[:id] }, mixed.reject { |e| e[:series_id] }.map { |e| e[:id] },
                 "nobody else's card moves"
  end

  test "parts posted days apart stay newest first" do
    now = Time.utc(2026, 12, 10, 19, 0)
    parts = [ part(1, 1, at: now - 6.days), part(2, 2, at: now - 3.days), part(3, 3, at: now - 2.hours) ]

    mixed = FeedMix.call(parts, seed: "viewer:day")

    assert_equal [ 3, 2, 1 ], mixed.map { |e| e[:part] }
  end

  test "two series by one author are each put in order on their own" do
    now = Time.utc(2026, 12, 10, 19, 0)
    a = (1..3).map { |n| part(10 + n, n, at: now + n.seconds, series: 1) }
    b = (1..3).map { |n| part(20 + n, n, at: now + 10.seconds + n.seconds, series: 2) }

    mixed = FeedMix.call(a + b, seed: "viewer:day")

    assert_equal [ 1, 2, 3 ], mixed.select { |e| e[:series_id] == 1 }.map { |e| e[:part] }
    assert_equal [ 1, 2, 3 ], mixed.select { |e| e[:series_id] == 2 }.map { |e| e[:part] }
  end

  test "an order asked for (Trending) is left alone" do
    now = Time.utc(2026, 12, 10, 19, 0)
    parts = [ part(3, 3, at: now), part(1, 1, at: now + 1.second), part(2, 2, at: now + 2.seconds) ]

    assert_equal [ 3, 1, 2 ], FeedMix.call(parts, seed: "x", keep_order: true).map { |e| e[:part] }
  end

  # ── New members are lifted, but never flood the feed ──

  test "a new member's post is ordered as if it were about 18 hours newer" do
    older_new = entry(2, :newbie, 12 * 60).merge(newcomer: true)
    entries = [ entry(1, :regular, 60), older_new, entry(3, :other, 20 * 60) ]
    assert_equal [ 2, 1, 3 ], FeedMix.call(entries, seed: "x").map { |e| e[:id] }
    assert_equal [ 1, 2, 3 ], FeedMix.call(entries.map { |e| e.merge(newcomer: false) }, seed: "x").map { |e| e[:id] }
  end

  test "at most one lifted newcomer card in any five; the rest wait for room or their own time" do
    newcomers = (1..6).map { |i| entry(i, "new#{i}", 3 * 60 + i).merge(newcomer: true) }
    regulars = (1..30).map { |i| entry(100 + i, "reg#{i % 8}", i * 30) }
    mixed = FeedMix.call(newcomers + regulars, seed: "x")

    assert_equal (newcomers + regulars).map { |e| e[:id] }.sort, mixed.map { |e| e[:id] }.sort, "nothing lost or doubled"
    lifted = mixed.each_index.select { |i| mixed[i][:newcomer] }
    lifted.each_cons(2) { |a, b| assert_operator b - a, :>=, FeedMix::NEWCOMER_EVERY }
    assert_operator lifted.size, :<, newcomers.size, "some went back to their own time"
    assert_equal 0, lifted.first, "the first still comes to the top"
  end

  test "a post that is both waiting and new takes the larger lift, not both" do
    both = entry(2, :newbie, 20 * 60).merge(newcomer: true, waiting: true)
    entries = [ entry(1, :regular, 60), both ]
    # 20h old with an 18h lift is 2h: behind the 1h-old post (a 24h lift would put it first).
    assert_equal [ 1, 2 ], FeedMix.call(entries, seed: "x").map { |e| e[:id] }
  end

  test "keep_order lists (Trending) are not lifted" do
    ranked = [ entry(1, :a, 5), entry(2, :b, 600).merge(newcomer: true), entry(3, :c, 9).merge(newcomer: true) ]
    assert_equal [ 1, 2, 3 ], FeedMix.call(ranked, seed: "s", keep_order: true).map { |e| e[:id] }
  end
end
