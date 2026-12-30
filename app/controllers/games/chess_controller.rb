# frozen_string_literal: true

module Games
  # The Lichess daily puzzle (scored once a day) and unlimited practice puzzles.
  class ChessController < ApplicationController
    before_action :authenticate_user!

    # GET /games/chess
    def show
      @puzzle = Lichess::DailyPuzzle.fetch
      @already_solved_today = solved_today?
    end

    # GET /games/chess/practice(?difficulty=easiest…hardest) — a fresh puzzle for
    # practice and the ladder, unlimited, no points.
    def practice
      puzzle = Lichess::DailyPuzzle.practice(params[:difficulty])
      if puzzle
        render json: { ok: true, puzzle: puzzle }
      else
        render json: { ok: false, error: "Couldn't fetch a practice puzzle right now." }, status: :bad_gateway
      end
    end

    # POST /games/chess/solved — record that the member solved today's puzzle
    def solved
      puzzle = Lichess::DailyPuzzle.fetch
      return render(json: { ok: false, error: "No puzzle right now." }, status: :bad_gateway) unless puzzle
      return render(json: { ok: false, error: "Already recorded today." }, status: :unprocessable_entity) if solved_today?

      score = score_for_rating(puzzle[:rating])
      attempt = current_user.game_attempts.create!(
        kind: :chess_puzzle,
        score: score,
        max_score: 5,
        details: { puzzle_id: puzzle[:id], rating: puzzle[:rating], themes: puzzle[:themes] }
      )
      render json: { ok: true, score: score, attempt_id: attempt.id }
    end

    private

    def solved_today?
      current_user.game_attempts.game_chess_puzzle.where("played_at >= ?", Time.current.beginning_of_day).exists?
    end

    def score_for_rating(rating)
      case rating
      when 0..1499    then 1
      when 1500..1999 then 2
      when 2000..2499 then 3
      else 5
      end
    end
  end
end
