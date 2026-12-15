# frozen_string_literal: true

# Monday morning: tells the owner and admins of each active community that
# their weekly pulse is ready, when there is something in it to act on.
class CommunityPulseJob < ApplicationJob
  queue_as :default

  def perform
    Community.where("members_count >= 3").find_each do |community|
      next unless Community::Pulse.new(community).needs_attention?

      community.community_memberships.where(role: %i[owner admin]).where.not(notify: :muted).includes(:user).find_each do |membership|
        Notification.create!(user: membership.user, notifiable: community, notification_type: :community_pulse)
      end
    rescue StandardError => e
      Rails.logger.error("[CommunityPulseJob] community #{community.id}: #{e.class}: #{e.message}")
    end
  end
end
