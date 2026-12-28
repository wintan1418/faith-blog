# frozen_string_literal: true

# What a match page needs, as JSON: sent with the page, over QuizDuelChannel
# after every change, and on request when a phone comes back to the app.
# The right answer to a question is only included once it has been played.
class QuizDuel::State
  include Rails.application.routes.url_helpers

  def initialize(duel)
    @duel = duel
  end

  def as_json(*)
    d = @duel
    {
      id: d.id,
      status: d.expired? ? "expired" : d.status,
      game: d.game,
      game_name: d.game_name,
      race: d.race?,
      race_starts_at: d.race? ? d.turn_started_at&.iso8601(3) : nil,
      theme: d.theme_label,
      difficulty: d.difficulty,
      host: player(d.host),
      guest: d.guest && player(d.guest),
      invitee_id: d.invitee_id,
      total: d.total,
      turn_index: d.turn_index,
      turn_user_id: d.turn_user_id,
      turn_seconds: d.race? ? QuizDuel::RACE_SECONDS : QuizDuel::TURN_SECONDS,
      turn_deadline: d.turn_deadline&.iso8601(3),
      server_now: Time.current.iso8601(3),
      expires_at: d.expires_at.iso8601,
      host_score: d.host_score,
      guest_score: d.guest_score,
      winner_id: d.winner_id,
      left_by_id: d.left_by_id,
      can_claim_user_id: d.claimable_by_id,
      rematch: d.rematch_id && { id: d.rematch_id, host_id: QuizDuel.where(id: d.rematch_id).pick(:host_id) },
      answers: d.answers,
      questions: questions
    }
  end

  private

  def questions
    d = @duel
    return [] if d.race?
    d.questions.each_with_index.filter_map do |row, i|
      next unless i <= d.turn_index

      item = { index: i, prompt: row["prompt"], choices: row["choices"] }
      if i < d.turn_index || !d.playing?
        item.merge!(correct_index: row["correct_index"], reference: row["reference"], explanation: row["explanation"])
      end
      item
    end
  end

  def player(user)
    { id: user.id, name: user.display_name, username: user.username, avatar: avatar_path(user) }
  end

  def avatar_path(user)
    avatar = user.profile&.avatar
    return nil unless avatar&.attached? && avatar.variable?

    rails_representation_path(avatar.variant(resize_to_fill: [ 96, 96 ], format: :webp), only_path: true)
  rescue StandardError
    nil
  end
end
