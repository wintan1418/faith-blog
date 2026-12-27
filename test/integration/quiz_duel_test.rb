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
      @duel = ping!(theme: "the_cross")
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
    assert_select ".duel-waiting-row", count: 0

    post join_quiz_duel_path(duel)
    assert_equal "You can't play this member.", flash[:alert]

    sign_in @late
    get games_path
    assert_select ".duel-waiting-row", text: /#{@host.display_name}/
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
    hosted = ping!
    joined = QuizDuel.create!(host: @friend)
    joined.join!(@host)

    @host.destroy!
    refute QuizDuel.exists?(hosted.id)
    assert_equal 0, @friend.notifications.quiz_duel_invite.count
    assert_nil joined.reload.guest_id
  end
end
