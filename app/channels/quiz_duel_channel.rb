# frozen_string_literal: true

# A match's live stream. Only its host, its guest and (for a rematch or a
# direct challenge) its invitee may listen.
class QuizDuelChannel < ApplicationCable::Channel
  def subscribed
    duel = QuizDuel.find_by(id: params[:duel_id])
    return reject unless duel && [ duel.host_id, duel.guest_id, duel.invitee_id ].include?(current_user.id)

    stream_for duel
  end
end
