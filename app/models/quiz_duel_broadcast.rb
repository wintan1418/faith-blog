# frozen_string_literal: true

# The live side of a QuizDuel: the match's own stream for its two players,
# and the lobby stream every signed-in page listens to for pings.
module QuizDuelBroadcast
  module_function

  def state(duel)
    QuizDuelChannel.broadcast_to(duel, duel.state)
  rescue StandardError => e
    Rails.logger.warn("[QuizDuel] state broadcast failed: #{e.class}: #{e.message}")
  end

  def ping(duel)
    Turbo::StreamsChannel.broadcast_append_to(QuizDuel::LOBBY_STREAM, target: "duel-pings",
      partial: "quiz_duels/ping", locals: { duel: duel })
  rescue StandardError => e
    Rails.logger.warn("[QuizDuel] ping broadcast failed: #{e.class}: #{e.message}")
  end

  def ping_gone(duel)
    Turbo::StreamsChannel.broadcast_remove_to(QuizDuel::LOBBY_STREAM, target: "duel-ping-#{duel.id}")
  rescue StandardError => e
    Rails.logger.warn("[QuizDuel] ping removal failed: #{e.class}: #{e.message}")
  end
end
