# frozen_string_literal: true

# A Fellowship game's live stream, one per player: only its host, its guest
# and (for an invite by name) its invitee may listen, each to their own.
# The page also says when its player is typing ("Tola is writing…").
class FellowshipChannel < ApplicationCable::Channel
  TYPING_EVERY = 2.seconds

  def subscribed
    game = FellowshipGame.find_by(id: params[:game_id])
    return reject unless game && [ game.host_id, game.guest_id, game.invitee_id ].include?(current_user.id)

    @game_id = game.id
    stream_for [ game, current_user ]
  end

  def typing
    return if @last_typing && @last_typing > TYPING_EVERY.ago

    @last_typing = Time.current
    game = FellowshipGame.find_by(id: @game_id)
    FellowshipBroadcast.typing(game, current_user) if game&.playing? && game.player?(current_user)
  end
end
