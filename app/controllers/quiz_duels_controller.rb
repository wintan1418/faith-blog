# frozen_string_literal: true

# Live Bible Quiz matches: ping, join, take turns. See QuizDuel.
class QuizDuelsController < ApplicationController
  before_action :authenticate_user!
  before_action :set_duel, except: %i[new create]
  member_rate_limit to: 20, within: 1.hour, only: :create, name: "quiz-duel-ping",
                    message: "That's a lot of pings in an hour. Give it a little while."
  member_rate_limit to: 240, within: 10.minutes, only: :answer, name: "quiz-duel-answer", json: true

  # GET /games/duels/new — which game?
  def new
    @games = QuizDuel::Games::ALL.values
  end

  # POST /games/duels — "who wants a match?"
  def create
    game = QuizDuel::Games.fetch(params[:game])
    theme = game.themed ? params[:theme].presence : nil
    theme = nil unless theme.nil? || Ai::Bible::QuizGenerator::THEMES.key?(theme)
    difficulty = params[:difficulty].presence
    difficulty = nil unless difficulty.nil? || Ai::Bible::QuizGenerator::DIFFICULTIES.include?(difficulty)

    # One open ping at a time: a second tap goes back to the one waiting.
    waiting = QuizDuel.waiting.find_by(host_id: current_user.id)
    return redirect_to(quiz_duel_path(waiting)) if waiting

    buzz = !QuizDuel.recent_ping_by?(current_user)
    duel = QuizDuel.create!(host: current_user, game: game.key, theme: theme, difficulty: difficulty)
    QuizDuelRoundJob.perform_later(duel) if game.prepare_ahead
    QuizDuelBroadcast.ping(duel)
    QuizDuelInviteJob.perform_later(duel) if buzz
    redirect_to quiz_duel_path(duel)
  end

  # GET /games/duels/:id(.json) — the JSON is how a phone catches up after
  # the app was in the background or the connection dropped.
  def show
    respond_to do |format|
      format.html { @player = @duel.player?(current_user) }
      format.json { render json: @duel.state }
    end
  end

  # POST /games/duels/:id/join
  def join
    refusal = @duel.join!(current_user)
    flash[:alert] = refusal if refusal
    redirect_to quiz_duel_path(@duel)
  end

  # POST /games/duels/:id/answer — JSON
  def answer
    choice = params[:choice].nil? || params[:choice] == "" ? nil : params[:choice].to_i
    counted = @duel.answer!(user: current_user, index: params[:index].to_i, choice: choice,
                            timeout: ActiveModel::Type::Boolean.new.cast(params[:timeout]))
    render json: { ok: counted, state: @duel.reload.state }
  end

  # POST /games/duels/:id/claim — the other player left: end it, take the win.
  def claim
    @duel.claim!(current_user)
    render json: { ok: true, state: @duel.reload.state }
  end

  # POST /games/duels/:id/cancel
  def cancel
    @duel.cancel!(current_user)
    redirect_to games_path, notice: "Ping cancelled."
  end

  # POST /games/duels/:id/rematch
  def rematch
    fresh = @duel.rematch!(current_user)
    redirect_to quiz_duel_path(fresh || @duel)
  end

  private

  def set_duel
    @duel = QuizDuel.find(params[:id])
  end
end
