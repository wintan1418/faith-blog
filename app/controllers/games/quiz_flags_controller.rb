# frozen_string_literal: true

module Games
  # POST /games/quiz/flag — a player reports a faulty question: the answer
  # is wrong, the question is unclear, it's not in the Bible / the reference
  # is wrong, it doesn't fit the theme, or something else (+ optional note).
  # Reports go to Admin → Reports; two flags retire the question meanwhile.
  class QuizFlagsController < ApplicationController
    before_action :authenticate_user!

    def create
      question = BibleQuizQuestion.find_by(id: params[:question_id])
      return render(json: { ok: false }, status: :not_found) unless question

      question.report!(reporter: current_user, reason: params[:reason], note: params[:note])
      render json: { ok: true }
    end
  end
end
