# frozen_string_literal: true

module Games
  # A round of one question kind from the pool (Reference Scramble plays
  # "reference" questions in the shared quiz UI). A pool too thin for the
  # round is topped up from the AI on this request, at most three batches.
  class KindRound < PoolRound
    AI_TRIES = 3

    def initialize(kind)
      @kind = kind
    end

    def call(user:, params:)
      length = length_from(params)
      difficulty = difficulty_from(params)
      filter = { user: user, kind: @kind, difficulty: difficulty, count: length }

      rows = BibleQuizQuestion.sample_for(**filter)
      AI_TRIES.times do
        break if rows.size >= length

        import_generated(difficulty)
        rows = BibleQuizQuestion.sample_for(**filter)
      end

      { ok: true, questions: serve(user, rows), difficulty: difficulty }
    end

    def log_tag
      "FilteredQuiz #{@kind}"
    end

    private

    # Keep only this kind from the AI batch.
    def import_generated(difficulty)
      generated = Ai::Bible::QuizGenerator.call(difficulty: difficulty)
      BibleQuizQuestion.import_from_generator!(generated.select { |q| q.kind == @kind })
    rescue Ai::Bible::QuizGenerator::ParseError, Ai::Moderation::Client::Error => e
      Rails.logger.warn("[#{log_tag}] #{e.class}: #{e.message}")
    end
  end
end
