# frozen_string_literal: true

require "test_helper"

# Live Bible Quiz matches: one member pings, the first to join plays, they
# take turns, the server scores, and nobody's page sees an answer early.
class QuizDuelTest < ActionDispatch::IntegrationTest
  setup do
    ENV["AI_MODERATION_STUB"] = "1"
    @host, @guest, @late, @friend = %w[qd_host qd_guest qd_late qd_friend].map { |name| create_member(name) }
    10.times do |i|
      BibleQuizQuestion.create!(
        kind: "what_does", prompt: "In John 3:#{i + 1}, which word comes first, question #{i}?",
        choices: [ "Verily", "Behold", "And", "For" ], correct_index: 0,
        reference: "John 3:#{i + 1}", explanation: "KJV John 3:#{i + 1}", theme: "the_cross", difficulty: "easy"
      )
    end
  end

  def ping!(as: @host, **params)
    sign_in as
    post quiz_duels_path, params: params
    QuizDuel.order(:id).last
  end

  def answer!(duel, index:, choice:, timeout: false)
    post answer_quiz_duel_path(duel), params: { index: index, choice: choice, timeout: timeout }, as: :json
    response.parsed_body
  end

  test "a ping opens a match and tells the host's recent brethren" do
    ConnectionRequest.new(sender: @host, receiver: @friend, status: :accepted).save!(validate: false)
    @friend.update_column(:last_seen_at, 1.day.ago)

    assert_difference -> { @friend.notifications.quiz_duel_invite.count } => 1 do
      perform_enqueued_jobs(only: QuizDuelInviteJob) { @duel = ping!(theme: "the_cross") }
    end
    assert_redirected_to quiz_duel_path(@duel)
    assert @duel.open?
    assert_equal "the_cross", @duel.theme

    # A second tap goes back to the ping that's waiting.
    assert_no_difference -> { QuizDuel.count } do
      post quiz_duels_path
    end
    assert_redirected_to quiz_duel_path(@duel)
  end

  test "the first to join plays and a second joiner is turned away" do
    duel = ping!
    sign_in @guest
    post join_quiz_duel_path(duel)
    assert_redirected_to quiz_duel_path(duel)
    duel.reload
    assert duel.playing?
    assert_equal @guest, duel.guest
    assert_equal 10, duel.total

    sign_in @late
    post join_quiz_duel_path(duel)
    assert_equal "Someone else got there first.", flash[:alert]
    assert_equal @guest, duel.reload.guest
  end

  test "players take turns and the score decides the winner" do
    duel = ping!
    sign_in @guest
    post join_quiz_duel_path(duel)

    # Not the guest's turn yet: question 0 is the host's.
    refute answer!(duel, index: 0, choice: 0)["ok"]

    10.times do |i|
      sign_in(i.even? ? @host : @guest)
      # The host gets every one right, the guest misses every one.
      body = answer!(duel, index: i, choice: i.even? ? 0 : 2)
      assert body["ok"], "answer #{i} should count"
    end

    duel.reload
    assert duel.finished?
    assert_equal 5, duel.host_score
    assert_equal 0, duel.guest_score
    assert_equal @host, duel.winner
  end

  test "the state never shows the answer to a question still in play" do
    duel = ping!
    sign_in @guest
    post join_quiz_duel_path(duel)
    state = duel.reload.state
    current = state[:questions].find { |q| q[:index] == 0 }
    assert current
    refute current.key?(:correct_index)
    assert_equal 1, state[:questions].size

    sign_in @host
    answer!(duel, index: 0, choice: 0)
    state = duel.reload.state
    assert_equal 0, state[:questions].find { |q| q[:index] == 0 }[:correct_index]
    refute state[:questions].find { |q| q[:index] == 1 }.key?(:correct_index)
  end

  test "the other player can only close a turn once its time has run out" do
    duel = ping!
    sign_in @guest
    post join_quiz_duel_path(duel)

    refute answer!(duel, index: 0, choice: nil, timeout: true)["ok"]
    travel (QuizDuel::FIRST_TURN_LEAD + QuizDuel::TURN_SECONDS.seconds + QuizDuel::TIMEOUT_GRACE + 1.second) do
      assert answer!(duel, index: 0, choice: nil, timeout: true)["ok"]
    end
    duel.reload
    assert_equal 1, duel.turn_index
    assert_equal 0, duel.host_score
    assert_nil duel.answers.first["choice"]
  end

  test "the host can cancel a ping, and an old ping can't be joined" do
    duel = ping!
    post cancel_quiz_duel_path(duel)
    assert duel.reload.cancelled?

    stale = QuizDuel.create!(host: @friend)
    travel QuizDuel::OPEN_FOR + 1.second do
      sign_in @guest
      post join_quiz_duel_path(stale)
      assert_equal "That ping timed out.", flash[:alert]
    end
  end

  test "a blocked member can't join and doesn't see the ping on Games" do
    duel = ping!
    MessageBlock.create!(blocker: @host, blocked: @guest)
    sign_in @guest
    get games_path
    assert_select "[data-testid=games-quiz-duel]"
    assert_select ".duel-ping.is-row", count: 0

    post join_quiz_duel_path(duel)
    assert_equal "You can't play this member.", flash[:alert]

    sign_in @late
    get games_path
    assert_select ".duel-ping.is-row", text: /#{@host.display_name}/
  end

  test "a rematch is offered only to the other player" do
    duel = ping!
    sign_in @guest
    post join_quiz_duel_path(duel)
    10.times do |i|
      sign_in(i.even? ? @host : @guest)
      answer!(duel, index: i, choice: 0)
    end

    sign_in @guest
    post rematch_quiz_duel_path(duel)
    fresh = QuizDuel.find(duel.reload.rematch_id)
    assert_redirected_to quiz_duel_path(fresh)
    assert_equal @guest, fresh.host
    assert_equal @host, fresh.invitee
    assert_equal fresh.host_id, duel.state[:rematch][:host_id]

    sign_in @late
    post join_quiz_duel_path(fresh)
    assert_equal "That match is for someone else.", flash[:alert]

    sign_in @host
    post join_quiz_duel_path(fresh)
    assert fresh.reload.playing?
  end

  test "the match page loads for a player" do
    duel = ping!
    get quiz_duel_path(duel)
    assert_response :success
    assert_select "[data-controller=quiz-duel]"
  end

  test "deleting a member takes their pings and alerts with them, and keeps matches they joined" do
    ConnectionRequest.new(sender: @host, receiver: @friend, status: :accepted).save!(validate: false)
    @friend.update_column(:last_seen_at, 1.hour.ago)
    hosted = perform_enqueued_jobs(only: QuizDuelInviteJob) { ping! }
    assert_equal 1, @friend.notifications.quiz_duel_invite.count
    joined = QuizDuel.create!(host: @friend)
    joined.join!(@host)

    @host.destroy!
    refute QuizDuel.exists?(hosted.id)
    assert_equal 0, @friend.notifications.quiz_duel_invite.count
    assert_nil joined.reload.guest_id
  end

  test "after two missed turns in a row the other player can claim the match" do
    duel = ping!
    sign_in @guest
    post join_quiz_duel_path(duel)
    sign_in @host
    answer!(duel, index: 0, choice: 0)

    # The guest misses question 1; the host answers 2; the guest misses 3.
    late = QuizDuel::TURN_SECONDS.seconds + QuizDuel::REVEAL_PAUSE + QuizDuel::TIMEOUT_GRACE + 1.second
    travel(late) { assert answer!(duel, index: 1, choice: nil, timeout: true)["ok"] }
    travel(late) { assert answer!(duel, index: 2, choice: 0)["ok"] }
    post claim_quiz_duel_path(duel), as: :json
    refute duel.reload.finished?, "one missed turn is not enough"
    travel(late * 2) { assert answer!(duel, index: 3, choice: nil, timeout: true)["ok"] }

    sign_in @guest
    post claim_quiz_duel_path(duel), as: :json
    refute duel.reload.finished?, "the player who left can't claim"

    sign_in @host
    post claim_quiz_duel_path(duel), as: :json
    duel.reload
    assert duel.finished?
    assert_equal @host, duel.winner
    assert_equal @guest, duel.left_by
    assert_equal({ won: 1, lost: 0, tied: 0 }, QuizDuel.record_for(@host))
    assert_equal({ won: 0, lost: 1, tied: 0 }, QuizDuel.record_for(@guest))
  end

  test "a phone back from the background can fetch the match state" do
    duel = ping!
    get quiz_duel_path(duel, format: :json)
    assert_response :success
    assert_equal duel.id, response.parsed_body["id"]
    assert_equal "open", response.parsed_body["status"]
  end

  test "Games lists waiting pings with the same partial and shows a record" do
    ping!
    sign_in @guest
    get games_path
    assert_select "#duel-waiting-#{QuizDuel.last.id}.duel-ping.is-row"
  end

  def verse_round(tag)
    Array.new(5) do |i|
      { kind: "verse_memory", prompt: "For God so loved the ____ (#{tag} #{i})", choices: %w[world church law day],
        correct_index: 0, reference: "John 3:16", explanation: "KJV" }
    end
  end

  test "an AI game's round is written while the ping waits, and joining uses it" do
    calls = 0
    fake = -> { calls += 1; verse_round(calls) }
    Ai::Bible::VerseMemoryRound.stub(:call, fake) do
      perform_enqueued_jobs(only: QuizDuelRoundJob) { @duel = ping!(game: "verse_memory", theme: "the_cross") }
    end
    @duel.reload
    assert_equal "verse_memory", @duel.game
    assert_nil @duel.theme, "only Bible Quiz has themes"
    assert_equal 10, @duel.round.size
    assert_equal 2, calls

    sign_in @guest
    Ai::Bible::VerseMemoryRound.stub(:call, -> { flunk "the round was already written" }) do
      post join_quiz_duel_path(@duel)
    end
    assert @duel.reload.playing?
    assert_equal "Verse Memory", @duel.state[:game_name]

    sign_in @host
    assert answer!(@duel, index: 0, choice: 0)["ok"]
    assert_equal 1, @duel.reload.host_score
  end

  test "if the round isn't ready yet, joining writes it" do
    duel = Ai::Christian::HistoryQuiz.stub(:call, -> { raise "not yet" }) { ping!(game: "church_history") }
    assert_empty duel.reload.round

    rows = Array.new(5) do |i|
      Ai::Christian::HistoryQuiz::Question.new(kind: "history", prompt: "Who wrote the 95 Theses? #{i}#{rand}",
                                               choices: %w[Luther Calvin Knox Wesley], correct_index: 0,
                                               reference: "1517", explanation: "Wittenberg")
    end
    sign_in @guest
    Ai::Christian::HistoryQuiz.stub(:call, -> { rows.map { |q| q.dup.tap { |c| c.prompt = "#{q.prompt}-#{rand}" } } }) do
      post join_quiz_duel_path(duel)
    end
    duel.reload
    assert duel.playing?
    assert_equal 10, duel.total
  end

  test "Reference Scramble draws from the question bank" do
    10.times do |i|
      BibleQuizQuestion.create!(kind: "reference", prompt: "\"Jesus wept\" is in which chapter and verse? #{i}",
                                choices: [ "John 11:#{35 + i}", "Luke 2:1", "Mark 1:1", "Acts 1:8" ], correct_index: 0,
                                reference: "John 11:#{35 + i}", explanation: "KJV", difficulty: "easy")
    end
    duel = ping!(game: "reference_scramble")
    sign_in @guest
    post join_quiz_duel_path(duel)
    duel.reload
    assert duel.playing?
    assert_equal 10, duel.total
    assert duel.question_ids.all?, "bank questions are marked as seen"
  end

  test "the picker lists every game, and each game's page has Play live" do
    sign_in @host
    get new_quiz_duel_path
    QuizDuel::Games.keys.each { |key| assert_select "[data-testid=duel-pick-#{key}]" }
    { games_quiz_path => "bible_quiz", games_verse_memory_path => "verse_memory",
      games_character_match_path => "character_match", games_history_path => "church_history",
      games_pic_word_path => "pic_word",
      games_reference_scramble_path => "reference_scramble" }.each do |path, game|
      get path
      assert_select "[data-duel-game=#{game}]", 1, "#{path} should offer a live #{game} match"
    end
  end

  test "4 Pics 1 Word plays as a live match" do
    rows = ->(tag) {
      Array.new(5) do |i|
        { kind: "pic_word", prompt: "🌊🚢🐟😮 #{tag}#{i}", choices: [ "Jonah", "Noah", "Moses", "Peter" ],
          correct_index: 0, reference: "Jonah 1:17", explanation: "A great fish" }
      end
    }
    calls = 0
    Ai::Bible::PicWordRound.stub(:call, -> { calls += 1; rows.call(calls) }) do
      perform_enqueued_jobs(only: QuizDuelRoundJob) { @duel = ping!(game: "pic_word") }
    end
    assert_equal 10, @duel.reload.round.size
    sign_in @guest
    post join_quiz_duel_path(@duel)
    assert @duel.reload.playing?
    assert_equal "4 Pics 1 Word", @duel.state[:game_name]
  end

  # ── Word Hunt race ──────────────────────────────────────────────

  def trace!(hunt, word)
    spot = hunt.words.find { |w| w["word"] == word }
    last = [ spot["r"] + spot["dr"] * (word.length - 1), spot["c"] + spot["dc"] * (word.length - 1) ]
    post word_hunt_find_path, params: { hunt_id: hunt.id, from: [ spot["r"], spot["c"] ], to: last }, as: :json
    response.parsed_body
  end

  test "a Word Hunt race: its own grid, first finder scores, the last word ends it" do
    duel = ping!(game: "word_hunt")
    sign_in @guest
    post join_quiz_duel_path(duel)
    duel.reload
    hunt = duel.word_hunt
    assert duel.playing?
    assert_equal 10, hunt.words.size
    assert_equal 12, hunt.size
    assert_not_equal hunt, WordHunt.current, "the shared hunt stays separate"
    assert_equal "Word Hunt", duel.state[:game_name]
    assert duel.state[:race]

    words = hunt.word_list
    refute trace!(hunt, words[0])["ok"], "no finds before the start"

    travel QuizDuel::FIRST_TURN_LEAD + 1.second do
      assert trace!(hunt, words[0])["ok"]
      sign_in @host
      refute trace!(hunt, words[0])["ok"], "a word scores once"
      words[1..5].each { |w| assert trace!(hunt, w)["ok"] }
      assert_equal [ 5, 1 ], duel.reload.then { |d| [ d.host_score, d.guest_score ] }
      sign_in @guest
      words[6..].each { |w| assert trace!(hunt, w)["ok"] }
    end
    duel.reload
    assert duel.finished?
    assert_equal [ 5, 5 ], [ duel.host_score, duel.guest_score ]
    assert_nil duel.winner_id, "a tie"
  end

  test "a Word Hunt race ends when time is up, and only players can find" do
    duel = ping!(game: "word_hunt")
    sign_in @guest
    post join_quiz_duel_path(duel)
    duel.reload
    hunt = duel.word_hunt

    travel QuizDuel::FIRST_TURN_LEAD + 1.second do
      sign_in @late
      refute trace!(hunt, hunt.word_list.first)["ok"]
      sign_in @host
      assert trace!(hunt, hunt.word_list.first)["ok"]
      post answer_quiz_duel_path(duel), params: { index: 0, timeout: true }, as: :json
      assert duel.reload.playing?, "not over before the time is up"
    end

    travel QuizDuel::FIRST_TURN_LEAD + QuizDuel::RACE_SECONDS.seconds + 2.seconds do
      QuizDuelRaceEndJob.perform_now(duel)
      duel.reload
      assert duel.finished?
      assert_equal @host.id, duel.winner_id
      sign_in @guest
      refute trace!(hunt, hunt.word_list.last)["ok"], "no finds after the end"
    end
  end

  test "the match page shows the race grid to players, and Word Hunt offers a race" do
    duel = ping!(game: "word_hunt")
    sign_in @guest
    post join_quiz_duel_path(duel)
    get quiz_duel_path(duel)
    assert_select ".duel-race[data-controller=word-hunt]"
    assert_select ".duel-race-words .wh-word", 10
    get word_hunt_path
    assert_select "[data-testid=word-hunt-live]"
    get new_quiz_duel_path
    assert_select "[data-testid=duel-pick-word_hunt]"
  end

  test "deleting a host removes their race match and its grid" do
    duel = ping!(game: "word_hunt")
    sign_in @guest
    post join_quiz_duel_path(duel)
    hunt_id = duel.reload.word_hunt.id
    @host.destroy!
    assert_not WordHunt.exists?(hunt_id)
  end
end

