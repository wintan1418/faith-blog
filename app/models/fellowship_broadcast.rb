# frozen_string_literal: true

# The live side of a FellowshipGame. Each player (and an invitee) listens on
# their own stream for the game, so each gets the state from their side and
# an answer never reaches the other page before both have locked in.
# Pings go out like live quiz pings: an open one on the lobby stream every
# signed-in page listens to, an invite by name on the invitee's own stream.
module FellowshipBroadcast
  module_function

  def state(game)
    [ game.host, game.guest, game.invitee ].compact.uniq.each do |user|
      FellowshipChannel.broadcast_to([ game, user ], { type: "state", state: game.state_for(user) })
    end
  rescue StandardError => e
    Rails.logger.warn("[Fellowship] state broadcast failed: #{e.class}: #{e.message}")
  end

  # "Tola is writing…": to the other player only, never stored.
  def typing(game, user)
    other = game.opponent_of(user)
    return unless other

    FellowshipChannel.broadcast_to([ game, other ], { type: "typing", user_id: user.id })
  rescue StandardError => e
    Rails.logger.warn("[Fellowship] typing broadcast failed: #{e.class}: #{e.message}")
  end

  def ping(game)
    Turbo::StreamsChannel.broadcast_append_to(FellowshipGame::LOBBY_STREAM, target: "duel-pings",
      partial: "fellowship_games/ping", locals: { game: game })
  rescue StandardError => e
    Rails.logger.warn("[Fellowship] ping broadcast failed: #{e.class}: #{e.message}")
  end

  # An invite by name shows only on the invitee's pages.
  def invite(game)
    return unless game.invitee

    Turbo::StreamsChannel.broadcast_append_to([ game.invitee, :badges ], target: "duel-pings",
      partial: "fellowship_games/ping", locals: { game: game })
  rescue StandardError => e
    Rails.logger.warn("[Fellowship] invite broadcast failed: #{e.class}: #{e.message}")
  end

  def ping_gone(game)
    targets = %W[fellowship-ping-#{game.id} fellowship-waiting-#{game.id}]
    streams = [ FellowshipGame::LOBBY_STREAM ]
    streams << [ game.invitee, :badges ] if game.invitee
    streams.each do |stream|
      targets.each { |target| Turbo::StreamsChannel.broadcast_remove_to(stream, target: target) }
    end
  rescue StandardError => e
    Rails.logger.warn("[Fellowship] ping removal failed: #{e.class}: #{e.message}")
  end
end
