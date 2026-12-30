# frozen_string_literal: true

# The games lobby: leaderboard, your stats, live matches waiting, and a card
# per game. Round-based games play in Games::RoundsController, chess in
# Games::ChessController.
class GamesController < ApplicationController
  before_action :authenticate_user!

  def index
    @window = params[:window].to_s.presence || "week"
    @leaderboard = GameAttempt.leaderboard(window: @window.to_sym, limit: 20)
    @my_rank = GameAttempt.user_rank(current_user, window: @window.to_sym)
    @my_stats = my_stats
    @recent_attempts = current_user.game_attempts.recent.limit(5)
    # Live Bible Quiz pings you could take right now.
    @waiting_duels = QuizDuel.waiting.where.not(host_id: [ current_user.id, *current_user.blocked_user_ids ])
                             .includes(host: :profile).order(created_at: :desc).limit(5)
    @duel_record = QuizDuel.record_for(current_user)
    # Your best single run per game, for the "Best: …" line on each card.
    @best_by_kind = current_user.game_attempts.group(:kind).maximum(:score).transform_keys(&:to_s)
    @chess_solved_today = current_user.game_attempts.game_chess_puzzle
                                      .where("played_at >= ?", Time.current.beginning_of_day).exists?
    # This week's champion per game — one crown per discipline.
    @champions = GameAttempt.kinds.keys.filter_map do |kind|
      row = GameAttempt.leaderboard(window: :week, limit: 1, kind: kind).first
      row && row.merge(kind: kind)
    end
  end

  private

  def my_stats
    week = current_user.game_attempts.this_week
    {
      plays_this_week:   week.count,
      score_this_week:   week.sum(:score),
      best_ever:         current_user.game_attempts.maximum(:score) || 0,
      lifetime_plays:    current_user.game_attempts.count
    }
  end
end
