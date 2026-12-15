# frozen_string_literal: true

# @mentions inside a community post or reply. Only members of that community
# can be mentioned; each gets one alert that says they were mentioned.
# The including model has `body`, `user` and `community`.
module CommunityMentions
  extend ActiveSupport::Concern

  HANDLE = /(?<![\w@])@([A-Za-z0-9_]{2,30})/

  def mentioned_handles = body.to_s.scan(HANDLE).flatten.map(&:downcase).uniq

  # The members this text mentions, never the writer themself.
  def mentioned_members
    handles = mentioned_handles
    return User.none if handles.empty?

    community.members.where("LOWER(users.username) IN (?)", handles).where.not(id: user_id)
  end

  def notify_mentions
    mentioned_members.find_each do |member|
      Notification.create!(user: member, actor: user, notifiable: self, notification_type: :community_mention)
    rescue StandardError => e
      Rails.logger.error("[#{self.class.name}] mention alert failed for user #{member.id}: #{e.class}: #{e.message}")
    end
  end
end
