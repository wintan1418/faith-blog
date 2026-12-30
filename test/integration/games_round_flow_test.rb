# frozen_string_literal: true

require "test_helper"
require "minitest/mock"

# Characterisation of every round-based game: the page, the generate JSON,
# the friendly failure, the submit that scores the round, and the one
# AI-round budget all games share. Written before the games moved to one
# shared round flow, so the paths, names, JSON and limits stay put.
class GamesRoundFlowTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper

  # route prefix => [GameAttempt kind, max_score cap]
  SUBMITS = {
    "quiz" => [ "bible_quiz", 50 ],
    "history" => [ "church_history", 50 ],
    "character_match" => [ "character_match", 50 ],
    "reference_scramble" => [ "reference_scramble", 50 ],
    "verse_memory" => [ "verse_memory", 20 ],
    "pic_word" => [ "pic_word", 20 ]
  }.freeze

  HISTORY_Q = Ai::Christian::HistoryQuiz::Question.new(
    kind: "history", prompt: "Who nailed 95 theses?", choices: %w[Luther Calvin Knox Hus],
    correct_index: 0, reference: "1517", explanation: "Wittenberg."
  )
  CHARACTER_Q = Ai::Bible::CharacterMatchRound::Question.new(
    kind: "character", prompt: "He built an ark.", choices: %w[Noah Moses Enoch Lot],
    correct_index: 0, difficulty: "easy", reference: "Genesis 6", explanation: "Walked with God."
  )
  HASH_Q = { kind: "verse_memory", prompt: "Jesus ____.", choices: %w[wept ran sat ate], correct_index: 0,
             reference: "John 11:35", explanation: "Jesus wept.", theme: "verse_memory", difficulty: "easy" }.freeze

  setup do
    @user = User.create!(username: "round_flow", email: "round_flow@example.com",
                         password: "password123", password_confirmation: "password123")
    sign_in @user
  end

  def json
    JSON.parse(response.body)
  end

  def make_pool_question(kind:, theme: "faith", difficulty: "easy")
    @seq = (@seq || 0) + 1
    choices = kind == "reference" ? [ "Romans 8:#{@seq}", "Acts 2:1", "John 3:16", "Jude 1:3" ] : %w[Romans Acts John Jude]
    BibleQuizQuestion.create!(kind: kind, prompt: "Pool question #{@seq}?", choices: choices,
                              correct_index: 0, reference: "Psalm #{@seq}:1", explanation: "KJV",
                              theme: theme, difficulty: difficulty)
  end

  test "every game page renders" do
    %w[quiz history character_match reference_scramble verse_memory pic_word].each do |game|
      get "/games/#{game}"
      assert_response :success, game
    end
  end

  test "route names and paths are unchanged" do
    assert_equal SUBMITS.keys.sort, Games::Round::ALL.keys.sort, "every round game has its three routes"
    SUBMITS.each_key do |game|
      assert_equal "/games/#{game}", send("games_#{game}_path")
      assert_equal "/games/#{game}/generate", send("games_#{game}_generate_path")
      assert_equal "/games/#{game}/submit", send("games_#{game}_submit_path")
    end
    assert_equal "/games/quiz/flag", games_quiz_flag_path
    assert_equal "/games/chess", games_chess_path
    assert_equal "/games/chess/solved", games_chess_solved_path
    assert_equal "/games/chess/practice", games_chess_practice_path
  end

  test "every submit records the right kind, clamps the score and returns the week rank" do
    SUBMITS.each do |game, (kind, cap)|
      assert_difference -> { @user.game_attempts.count }, 1 do
        post "/games/#{game}/submit", params: { score: 999, max_score: 999, duration_ms: 4200,
                                                details: { streak: 3, nested: { a: 1 } } }, as: :json
      end
      assert_response :success
      assert_equal %w[attempt_id ok rank], json.keys.sort, game
      attempt = @user.game_attempts.order(:id).last
      assert_equal kind, attempt.kind
      assert_equal cap, attempt.max_score
      assert_equal cap, attempt.score
      assert_equal 4200, attempt.duration_ms
      assert_equal 3, attempt.details["streak"]
      assert_kind_of String, attempt.details["nested"], "nested details are flattened to strings"
    end
  end

  test "a negative score is clamped to zero and max_score to at least one" do
    post "/games/pic_word/submit", params: { score: -5, max_score: 0 }, as: :json
    attempt = @user.game_attempts.order(:id).last
    assert_equal 0, attempt.score
    assert_equal 1, attempt.max_score
    assert_equal({}, attempt.details)
  end

  test "church history serves its AI round" do
    Ai::Christian::HistoryQuiz.stub :call, [ HISTORY_Q ] do
      post games_history_generate_path, as: :json
    end
    assert_response :success
    assert_equal({ "ok" => true, "questions" => [ { "kind" => "history", "prompt" => "Who nailed 95 theses?",
                                                    "choices" => %w[Luther Calvin Knox Hus], "correct_index" => 0,
                                                    "reference" => "1517", "explanation" => "Wittenberg." } ] }, json)
  end

  test "character match serves its AI round" do
    Ai::Bible::CharacterMatchRound.stub :call, [ CHARACTER_Q ] do
      post games_character_match_generate_path, as: :json
    end
    assert_equal({ "kind" => "character", "prompt" => "He built an ark.", "choices" => %w[Noah Moses Enoch Lot],
                   "correct_index" => 0, "difficulty" => "easy", "reference" => "Genesis 6",
                   "explanation" => "Walked with God." }, json["questions"].first)
    assert_equal %w[ok questions], json.keys
  end

  test "verse memory and pic word pass their rounds straight through" do
    { "verse_memory" => Ai::Bible::VerseMemoryRound, "pic_word" => Ai::Bible::PicWordRound }.each do |game, service|
      service.stub :call, [ HASH_Q ] do
        post "/games/#{game}/generate", as: :json
      end
      assert_response :success
      assert_equal({ "ok" => true, "questions" => [ HASH_Q.stringify_keys ] }, json, game)
    end
  end

  test "each AI game fails with its own friendly message" do
    cases = {
      "history" => [ Ai::Christian::HistoryQuiz, Ai::Christian::HistoryQuiz::ParseError,
                     "Couldn't fetch a fresh quiz. Try again in a moment." ],
      "history " => [ Ai::Christian::HistoryQuiz, Ai::Moderation::Client::Error,
                      "Couldn't fetch a fresh quiz. Try again in a moment." ],
      "character_match" => [ Ai::Bible::CharacterMatchRound, Ai::Bible::CharacterMatchRound::ParseError,
                             "Couldn't fetch a fresh round. Try again in a moment." ],
      "character_match " => [ Ai::Bible::CharacterMatchRound, Ai::Moderation::Client::Error,
                              "Couldn't fetch a fresh round. Try again in a moment." ],
      "verse_memory" => [ Ai::Bible::VerseMemoryRound, Ai::Bible::VerseMemoryRound::Error,
                          "Couldn't fetch a verse right now." ],
      "pic_word" => [ Ai::Bible::PicWordRound, Ai::Bible::PicWordRound::Error, "Couldn't fetch puzzles right now." ]
    }
    cases.each do |game, (service, error, message)|
      service.stub :call, ->(**) { raise error, "boom" } do
        post "/games/#{game.strip}/generate", as: :json
      end
      assert_response :bad_gateway, game
      assert_equal({ "ok" => false, "error" => message }, json, game)
    end
  end

  test "reference scramble serves its kind from the pool, filtered by difficulty" do
    5.times { make_pool_question(kind: "reference", difficulty: "hard") }
    make_pool_question(kind: "which_book", difficulty: "hard")

    Ai::Bible::QuizGenerator.stub :call, ->(**) { raise "pool is full; no AI" } do
      post games_reference_scramble_generate_path, params: { difficulty: "hard", length: 5 }, as: :json
    end
    assert_response :success
    assert_equal %w[difficulty ok questions], json.keys.sort
    assert_equal "hard", json["difficulty"]
    assert_equal 5, json["questions"].size
    assert(json["questions"].all? { |q| q["kind"] == "reference" })
    assert_equal %w[choices correct_index difficulty explanation id kind prompt reference theme],
                 json["questions"].first.keys.sort
  end

  test "reference scramble tops a thin pool up from the AI, at most three tries" do
    calls = 0
    Ai::Bible::QuizGenerator.stub :call, ->(**) { calls += 1; raise Ai::Bible::QuizGenerator::ParseError, "x" } do
      post games_reference_scramble_generate_path, params: { length: 99, difficulty: "bogus" }, as: :json
    end
    assert_response :success
    assert_equal 3, calls
    assert json["ok"]
    assert_nil json["difficulty"]
    assert_equal [], json["questions"]
  end

  test "the bible quiz says when a theme has nothing yet" do
    Ai::Moderation::Client.stub :stub?, true do
      post games_quiz_generate_path, params: { theme: "faith", difficulty: "easy" }, as: :json
    end
    assert_equal({ "ok" => false, "theme" => "faith", "difficulty" => "easy",
                   "error" => "We're still writing questions on Faith. Try again in a minute, or pick another theme." },
                 json)
  end

  test "the bible quiz serves a short themed round with a notice" do
    2.times { make_pool_question(kind: "which_book") }
    post games_quiz_generate_path, params: { theme: "faith", difficulty: "easy", length: 5 }, as: :json
    assert json["ok"]
    assert_equal 2, json["questions"].size
    assert_equal "Only 2 questions on Faith so far. More are being written, so play again soon for a full round.",
                 json["notice"]
  end

  test "all games share one hourly budget of 60 new rounds" do
    Ai::Christian::HistoryQuiz.stub :call, [ HISTORY_Q ] do
      Ai::Bible::PicWordRound.stub :call, [ HASH_Q ] do
        30.times { post games_history_generate_path, as: :json }
        30.times { post games_pic_word_generate_path, as: :json }
        assert_response :success

        post games_history_generate_path, as: :json
      end
    end
    assert_response :too_many_requests
    assert_equal({ "ok" => false,
                   "error" => "That's a lot of new rounds in an hour. Take a breather and try again soon." }, json)

    post games_quiz_submit_path, params: { score: 1, max_score: 5 }, as: :json
    assert_response :success, "submitting is not part of the budget"
  end

  test "signed-out visitors are sent to sign in" do
    sign_out @user
    get games_pic_word_path
    assert_redirected_to new_user_session_path
    post games_pic_word_generate_path
    assert_redirected_to new_user_session_path
  end
end
