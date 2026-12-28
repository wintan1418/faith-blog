# frozen_string_literal: true

# Buzzes the host's brethren who have been around lately, so a ping still
# finds someone when nobody's on the site this minute.
class QuizDuelInviteJob < ApplicationJob
  queue_as :default

  def perform(duel)
    return unless duel.open? && !duel.expired?

    host = duel.host
    ids = host.connections.map(&:id) - host.blocked_user_ids
    return if ids.empty?

    User.where(id: ids).where(last_seen_at: 14.days.ago..).order(last_seen_at: :desc)
        .limit(QuizDuel::PUSH_LIMIT).each do |member|
      Notification.create(user: member, actor: host, notifiable: duel, notification_type: :quiz_duel_invite)
    end
  end
end
