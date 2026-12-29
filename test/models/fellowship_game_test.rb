# frozen_string_literal: true

require "test_helper"

# A Fellowship game from invite to card: Amen, read, answer, reveal, next,
# three times; answers private until both lock in; leaving and praying.
class FellowshipGameTest < ActiveSupport::TestCase
  setup do
    ENV["AI_MODERATION_STUB"] = "1"
    @host, @guest, @late = %w[fg_host fg_guest fg_late].map { |name| create_member(name) }
  end

  def started(theme: "abiding")
    game = FellowshipGame.create!(host: @host, theme: theme)
    assert_nil game.join!(@guest)
    game.reload
  end

  def play_round(game, host_text: "Much fruit, from staying close.", guest_text: "The much fruit is His.")
    [ @host, @guest ].each { |u| assert game.read!(u) }
    assert game.answer!(@host, host_text)
    assert game.answer!(@guest, guest_text)
    assert game.revealed?
  end

  test "a new game takes the theme's three passages and waits for someone" do
    game = FellowshipGame.create!(host: @host, theme: "peace")
    assert game.open?
    assert_equal Fellowship::Passages.theme("peace").passages.map(&:id), game.passage_ids
    assert_in_delta FellowshipGame::OPEN_FOR.from_now, game.expires_at, 5
    assert_includes FellowshipGame.waiting, game

    refute FellowshipGame.new(host: @host, theme: "not-a-theme").valid?
  end

  test "the first to join plays and a second joiner is turned away" do
    game = started
    assert game.playing?
    assert_equal "Someone else got there first.", game.join!(@late)
    assert_equal @guest, game.reload.guest

    named = FellowshipGame.create!(host: @host, invitee: @guest, theme: "surprise")
    assert_equal "That invite is for someone else.", named.join!(@late)
    assert_equal "That's your own invite.", named.join!(@host)
    assert_nil named.join!(@guest)
  end

  test "both say Amen before reading, and steps out of order don't count" do
    game = started
    refute game.read!(@host), "no reading before Amen"
    assert game.amen!(@host)
    refute game.amen!(@host), "once is enough"
    refute game.both_said_amen?
    assert game.amen!(@guest)
    assert game.both_said_amen?

    refute game.answer!(@host, "Too soon"), "read it first"
    assert game.read!(@host)
    refute game.answer!(@host, "   "), "a blank answer doesn't lock in"
    assert game.answer!(@host, "Much fruit")
    refute game.answer!(@host, "Changed my mind"), "a locked answer stays locked"
    assert_equal "Much fruit", game.reload.round.dig("answers", @host.id.to_s, "text")
    refute game.answer!(@late, "Not playing")
  end

  test "an answer stays private from the other page until both lock in" do
    game = started
    [ @host, @guest ].each { |u| game.amen!(u) }
    game.read!(@host)
    game.answer!(@host, "A secret only I have written so far")

    guest_view = game.reload.state_for(@guest)
    refute_includes guest_view.to_json, "A secret only I have written"
    assert guest_view[:round][:locked][:other]
    refute guest_view[:round][:revealed]
    assert_nil guest_view[:round][:reveal]
    assert_equal "A secret only I have written so far", game.state_for(@host)[:round][:my_answer]
    # Someone who isn't playing never sees a round at all.
    assert_nil game.state_for(@late)[:round]

    game.read!(@guest)
    game.answer!(@guest, "Mine too")
    reveal = game.reload.state_for(@guest)[:round][:reveal]
    assert_equal "A secret only I have written so far", reveal[:theirs].map(&:first).join
    assert_equal "Mine too", reveal[:mine].map(&:first).join
  end

  test "three passages, reactions and next, then the card" do
    game = started
    [ @host, @guest ].each { |u| game.amen!(u) }
    3.times do |i|
      play_round(game)
      refute game.react!(@host, "shout"), "only the three reactions"
      assert game.react!(@host, "amen")
      assert_equal "amen", game.reload.state_for(@guest)[:round][:reveal][:their_reaction]
      assert game.next!(@host)
      refute game.next!(@host)
      assert_equal i, game.reload.round_index, "waits for both"
      assert game.next!(@guest)
    end
    game.reload
    assert game.finished?
    summary = game.state_for(@host)[:summary]
    assert_equal 3, summary[:rows].size
    assert_equal Fellowship::Passages.theme("abiding").passages.map(&:key_reference), summary[:rows].map { |r| r[:reference] }
    assert_equal 3, summary[:same_heart]
    assert_equal 0, summary[:new_eyes]
  end

  test "leaving ends the game and keeps what was shared" do
    game = started
    [ @host, @guest ].each { |u| game.amen!(u) }
    play_round(game)
    game.seen_by!(@guest)
    assert game.leave!(@host)
    game.reload
    assert game.finished?
    assert_equal @host.id, game.left_by_id
    assert_equal 1, game.state_for(@guest)[:summary][:rows].size
  end

  test "a partner who has gone quiet can be left behind" do
    game = started
    game.seen_by!(@host)
    game.update_column(:seen, game.seen.merge(@guest.id.to_s => 5.minutes.ago.iso8601))
    assert game.reload.state_for(@host)[:other_away]
    refute game.state_for(@guest)[:other_away]
    assert game.leave!(@host)
    assert_equal @guest.id, game.reload.left_by_id, "the one who went quiet is the one who left"
  end

  test "prayer requests and I prayed for you" do
    game = started
    refute game.prayed!(@host), "only once it's done"
    game.leave!(@host)
    game.reload
    assert game.prayer!(@guest, "Pray I stay close this year, not just busy.")
    assert_equal "Pray I stay close this year, not just busy.", game.reload.state_for(@host)[:summary][:their_prayer]

    assert_difference -> { @guest.notifications.fellowship_prayed.count } => 1 do
      assert game.prayed!(@host)
      refute game.prayed!(@host), "once a game"
    end
    note = @guest.notifications.fellowship_prayed.last
    assert_equal @host, note.actor
    assert_includes note.message, "prayed for you"
    assert game.reload.state_for(@guest)[:summary][:they_prayed]
  end

  test "a Fellowship night counts the passages each member shared in the hour" do
    game = started
    [ @host, @guest ].each { |u| game.amen!(u) }
    play_round(game)
    game.leave!(@host)
    counts = FridayNightLive.fellowship_counts(1.hour.ago..1.minute.from_now)
    assert_equal({ @host.id => 1, @guest.id => 1 }, counts)
    assert FridayNight::ACTIVITIES.key?("fellowship")
  end

  test "again with the same person: fresh passages, offered to the other" do
    game = started
    game.leave!(@host)
    fresh = game.reload.again!(@host)
    assert fresh.open?
    assert_equal @guest, fresh.invitee
    assert_empty fresh.passage_ids & game.passage_ids
    assert_equal fresh, game.reload.again!(@guest), "a second tap finds the same one"
    assert_equal fresh.id, game.state_for(@guest)[:rematch][:id]
  end
end
