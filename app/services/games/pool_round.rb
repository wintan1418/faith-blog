# frozen_string_literal: true

module Games
  # Shared by the rounds dealt from the BibleQuizQuestion pool: the round
  # lengths a member may pick, the difficulty filter, the question JSON, and
  # marking what was served as seen so the next round brings new questions.
  class PoolRound
    LENGTHS = [ 5, 10, 20 ].freeze

    def log_tag
      self.class.name.demodulize
    end

    private

    def length_from(params)
      length = params[:length].to_i
      LENGTHS.include?(length) ? length : 5
    end

    def difficulty_from(params)
      params[:difficulty].to_s.presence_in(Ai::Bible::QuizGenerator::DIFFICULTIES)
    end

    def serve(user, rows)
      BibleQuizQuestion.mark_seen!(user: user, question_ids: rows.map(&:id))
      rows.map do |r|
        { id: r.id, kind: r.kind, prompt: r.prompt, choices: r.choices, correct_index: r.correct_index,
          reference: r.reference, explanation: r.explanation, theme: r.theme, difficulty: r.difficulty }
      end
    end
  end
end
