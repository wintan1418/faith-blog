# frozen_string_literal: true

module Games
  # Every round-based game (Games::Round::ALL) plays through these three
  # actions: the game page, a fresh round as JSON, and the finished round's
  # score. Routes pass the game's key as params[:game].
  class RoundsController < ApplicationController
    before_action :authenticate_user!
    # Every new round can cost an AI call; all games share one budget.
    member_rate_limit to: 60, within: 1.hour, only: :generate, name: "ai-generate", json: true,
                      message: "That's a lot of new rounds in an hour. Take a breather and try again soon."
    before_action :set_game

    def show
      render @game.key
    end

    def generate
      render json: @game.deal(user: current_user, params: params)
    rescue *@game.errors => e
      Rails.logger.warn("[#{@game.log_tag}] #{e.class}: #{e.message}")
      render json: { ok: false, error: @game.failure }, status: :bad_gateway
    end

    def submit
      attempt = @game.record!(user: current_user, score: params[:score], max_score: params[:max_score],
                              duration_ms: params[:duration_ms], details: sanitized_game_details)
      render json: { ok: true, attempt_id: attempt.id, rank: GameAttempt.user_rank(current_user, window: :week) }
    end

    private

    def set_game
      @game = Games::Round.find(params[:game])
    end

    # `details` is free-form per-game stats stored as jsonb. We don't trust the
    # client, so instead of permit! (which let arbitrary nested structures in)
    # we keep at most 50 keys mapped to scalar values, dropping nested
    # hashes/arrays and truncating long strings.
    def sanitized_game_details
      raw = params[:details]
      return {} unless raw.is_a?(ActionController::Parameters)

      raw.to_unsafe_h.first(50).each_with_object({}) do |(key, value), acc|
        acc[key.to_s] = case value
        when String then value.first(1000)
        when Numeric, true, false, nil then value
        else value.to_s.first(1000)
        end
      end
    end
  end
end
