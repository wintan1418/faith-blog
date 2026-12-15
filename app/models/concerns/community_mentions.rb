# frozen_string_literal: true

# @mentions inside a community post or reply. Only members of that community
# who can see the channel can be mentioned; each gets one alert that says
# they were mentioned. An owner, admin or moderator can write @everyone to
# alert the whole channel. The including model has `body`, `user`,
# `community` and `mention_channel`.
module CommunityMentions
  extend ActiveSupport::Concern

  HANDLE = /(?<![\w@])@([A-Za-z0-9_]{2,30})/
  EVERYONE = /(?<![\w@])@everyone\b/i

  def mentioned_handles = body.to_s.scan(HANDLE).flatten.map(&:downcase).uniq - [ "everyone" ]

  def mentions_everyone? = body.to_s.match?(EVERYONE) && community.staff?(user)

  # The members this text mentions, never the writer themself, and never
  # someone who has muted the community.
  def mentioned_members
    people = community.audience(channel: mention_channel, level: :mentions, except: user_id)
    return people if mentions_everyone?

    handles = mentioned_handles
    handles.empty? ? User.none : people.where("LOWER(users.username) IN (?)", handles)
  end

  # After an edit: alert only the people this text did not already alert.
  def notify_new_mentions
    return unless saved_change_to_body?

    already = Notification.where(notifiable: self, notification_type: :community_mention).select(:user_id)
    notify_mentions(mentioned_members.where.not(id: already))
  end

  def notify_mentions(people = mentioned_members)
    people.find_each do |member|
      Notification.create!(user: member, actor: user, notifiable: self, notification_type: :community_mention)
    rescue StandardError => e
      Rails.logger.error("[#{self.class.name}] mention alert failed for user #{member.id}: #{e.class}: #{e.message}")
    end
  end
end
