# frozen_string_literal: true

module Games
  # One row per round-based game. Every one plays the same way: the page
  # asks for a round, the member plays it in the browser, and the finished
  # round is scored as a GameAttempt. A row says how that game deals its
  # round, which errors mean the AI couldn't, and how its score is capped.
  class Round
    attr_reader :key, :kind, :max_score, :errors, :failure

    # dealer: anything with call(user:, params:) returning the round's JSON.
    # errors / failure: what the dealer may raise when the AI can't help,
    # and the line the member sees then (with a 502).
    def initialize(key:, kind:, max_score:, dealer:, errors: [], failure: nil)
      @key = key
      @kind = kind
      @max_score = max_score
      @dealer = dealer
      @errors = errors
      @failure = failure
    end

    def deal(user:, params:)
      @dealer.call(user: user, params: params)
    end

    def log_tag
      @dealer.log_tag
    end

    # Scores never exceed the round's own max, which never exceeds the game's cap.
    def record!(user:, score:, max_score:, duration_ms:, details:)
      max_score = max_score.to_i.clamp(1, self.max_score)
      user.game_attempts.create!(kind: kind, score: score.to_i.clamp(0, max_score), max_score: max_score,
                                 duration_ms: duration_ms.to_i, details: details)
    end

    AI_FAILURES = [ Ai::Moderation::Client::Error ].freeze

    ALL = [
      new(key: "quiz", kind: :bible_quiz, max_score: 50, dealer: QuizRound.new),
      new(key: "history", kind: :church_history, max_score: 50,
          dealer: AiRound.new(Ai::Christian::HistoryQuiz),
          errors: [ Ai::Christian::HistoryQuiz::ParseError, *AI_FAILURES ],
          failure: "Couldn't fetch a fresh quiz. Try again in a moment."),
      # One AI call returns 5 fresh figure questions, easy → hard. Filtering the
      # quiz pool by a "character" kind never worked: QuizGenerator never emits one.
      new(key: "character_match", kind: :character_match, max_score: 50,
          dealer: AiRound.new(Ai::Bible::CharacterMatchRound),
          errors: [ Ai::Bible::CharacterMatchRound::ParseError, *AI_FAILURES ],
          failure: "Couldn't fetch a fresh round. Try again in a moment."),
      new(key: "reference_scramble", kind: :reference_scramble, max_score: 50, dealer: KindRound.new("reference")),
      new(key: "verse_memory", kind: :verse_memory, max_score: 20,
          dealer: AiRound.new(Ai::Bible::VerseMemoryRound),
          errors: [ Ai::Bible::VerseMemoryRound::Error ],
          failure: "Couldn't fetch a verse right now."),
      new(key: "pic_word", kind: :pic_word, max_score: 20,
          dealer: AiRound.new(Ai::Bible::PicWordRound),
          errors: [ Ai::Bible::PicWordRound::Error ],
          failure: "Couldn't fetch puzzles right now.")
    ].index_by(&:key).freeze

    def self.find(key)
      ALL.fetch(key.to_s)
    end
  end
end
