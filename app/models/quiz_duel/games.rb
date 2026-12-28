# frozen_string_literal: true

# The games a live match can be. Each one builds a round: a list of
# questions with a few choices, the same shape for every game, so the match
# plays the same way whatever the game.
#
# A round is an array of hashes: "prompt", "choices", "correct_index",
# "reference", "explanation", and "question_id" when it came from the
# question bank (so both players have it marked as seen).
module QuizDuel::Games
  # prepare_ahead: the round is written by AI, which takes a few seconds, so
  # QuizDuelRoundJob builds it as soon as the ping goes out.
  # A race game (Word Hunt) has no questions: both players play its own grid
  # at once, against the clock, instead of taking turns.
  Game = Data.define(:key, :name, :blurb, :themed, :prepare_ahead, :builder, :race) do
    def initialize(race: false, builder: nil, **rest) = super(race: race, builder: builder, **rest)

    def build(duel)
      return [] if race

      rows = builder.call(duel)
      rows = rows.uniq { |q| q["prompt"] }.first(QuizDuel::QUESTIONS)
      rows.first(rows.size - (rows.size % 2)) # the same number of turns each
    end
  end

  def self.from_bank(rows)
    rows.map do |r|
      { "prompt" => r.prompt, "choices" => r.choices, "correct_index" => r.correct_index,
        "reference" => r.reference, "explanation" => r.explanation, "question_id" => r.id }
    end
  end

  # AI rounds come in fives and take 6 to 8 seconds each, so a match asks
  # for two at once. A batch that fails (the AI sometimes answers in a shape
  # we can't read) gets one more try; a match may end up a little shorter.
  BATCHES = 2

  def self.from_ai(&batch)
    rows = Array.new(BATCHES) { Thread.new { ai_batch(&batch) } }.flat_map(&:value)
    rows += ai_batch(&batch) if rows.size < QuizDuel::QUESTIONS
    rows.map { |q| q.to_h.stringify_keys.slice("prompt", "choices", "correct_index", "reference", "explanation") }
  end

  def self.ai_batch
    Rails.application.executor.wrap { Array(yield) }
  rescue StandardError => e
    Rails.logger.warn("[QuizDuel::Games] AI batch failed: #{e.class}: #{e.message}")
    []
  end

  ALL = [
    Game.new(key: "bible_quiz", name: "Bible Quiz", blurb: "Books, characters and verses",
             themed: true, prepare_ahead: false,
             builder: ->(duel) {
               from_bank(BibleQuizQuestion.serve_round(user: duel.host, theme: duel.theme,
                                                        difficulty: duel.difficulty, count: QuizDuel::QUESTIONS))
             }),
    Game.new(key: "verse_memory", name: "Verse Memory", blurb: "Fill in the missing word",
             themed: false, prepare_ahead: true,
             builder: ->(_duel) { from_ai { Ai::Bible::VerseMemoryRound.call } }),
    Game.new(key: "character_match", name: "Character Match", blurb: "Name the person from the clues",
             themed: false, prepare_ahead: true,
             builder: ->(_duel) { from_ai { Ai::Bible::CharacterMatchRound.call } }),
    Game.new(key: "church_history", name: "Church History", blurb: "Fathers, reformers and missionaries",
             themed: false, prepare_ahead: true,
             builder: ->(_duel) { from_ai { Ai::Christian::HistoryQuiz.call } }),
    Game.new(key: "pic_word", name: "4 Pics 1 Word", blurb: "Four emoji, one Bible story",
             themed: false, prepare_ahead: true,
             builder: ->(_duel) { from_ai { Ai::Bible::PicWordRound.call } }),
    Game.new(key: "reference_scramble", name: "Reference Scramble", blurb: "Pick the chapter and verse",
             themed: false, prepare_ahead: false,
             builder: ->(duel) {
               from_bank(BibleQuizQuestion.sample_for(user: duel.host, kind: "reference", count: QuizDuel::QUESTIONS))
             }),
    Game.new(key: "word_hunt", name: "Word Hunt", blurb: "Race to find 10 hidden words",
             themed: false, prepare_ahead: false, race: true)
  ].index_by(&:key).freeze

  def self.keys = ALL.keys

  def self.fetch(key)
    ALL.fetch(key.to_s) { ALL.fetch("bible_quiz") }
  end
end
