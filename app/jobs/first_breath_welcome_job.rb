# frozen_string_literal: true

# Someone's first breath just went live: tell the welcome team, so someone
# says hello within the hour. People who get a reply on their first breath
# come back. At most DAILY_CAP of these alerts per team member a day.
class FirstBreathWelcomeJob < ApplicationJob
  queue_as :default

  DAILY_CAP = 10

  def perform(post_id)
    post = Post.find_by(id: post_id)
    return unless post&.first_breath? && post.feed_visible? && !post.anonymous?

    since = Time.current.beginning_of_day
    User.welcome_team.where.not(id: post.user_id).find_each do |member|
      next unless post.room_accessible_by?(member)
      next if member.blocked_user_ids.include?(post.user_id)

      alerts = Notification.where(user_id: member.id, notification_type: :first_breath)
      next if alerts.where(notifiable: post).exists?
      next if alerts.where(created_at: since..).count >= DAILY_CAP

      Notification.create(user: member, actor: post.user, notifiable: post, notification_type: :first_breath)
    end
  end
end
