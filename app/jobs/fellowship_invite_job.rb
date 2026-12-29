# frozen_string_literal: true

# An open Fellowship ping ("anyone"): buzzes the host's brethren who have
# been around lately, so it still finds someone when nobody's on the site
# this minute. (An invite by name buzzes just that one member.)
class FellowshipInviteJob < ApplicationJob
  queue_as :default

  def perform(game)
    return unless game.open? && !game.expired? && game.invitee_id.nil?

    host = game.host
    ids = host.connections.map(&:id) - host.blocked_user_ids
    return if ids.empty?

    User.where(id: ids).where(last_seen_at: 14.days.ago..).order(last_seen_at: :desc)
        .limit(FellowshipGame::PUSH_LIMIT).each do |member|
      Notification.create(user: member, actor: host, notifiable: game, notification_type: :fellowship_invite)
    end
  end
end
