# frozen_string_literal: true

# Writes an AI game's round while the ping waits for a partner, so joining
# is instant. If it isn't ready in time, joining builds it there and then.
class QuizDuelRoundJob < ApplicationJob
  queue_as :default

  def perform(duel)
    return unless duel.open? && duel.round.blank?

    rows = duel.game_definition.build(duel)
    duel.with_lock { duel.update!(round: rows) if duel.open? && duel.round.blank? }
  rescue StandardError => e
    Rails.logger.warn("[QuizDuelRoundJob] #{e.class}: #{e.message}")
  end
end
