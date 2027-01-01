# frozen_string_literal: true

# The 1st of each month: work anniversaries go to the notifications page (as
# on LinkedIn) instead of a card in the feed. Each member marking a year or
# more in their current role this month hears it themselves ("Celebrate it"),
# and their connections get "Congratulate …". Roles are stored by month, so
# this runs once a month; each role is announced once a year even if the job
# runs twice.
class WorkAnniversaryNotificationsJob < ApplicationJob
  queue_as :fanout

  def perform(today = Date.current)
    Experience.where(current: true)
              .where("EXTRACT(MONTH FROM start_on) = ? AND EXTRACT(YEAR FROM start_on) < ?", today.month, today.year)
              .includes(:user).find_each do |role|
      celebrant = role.user
      next unless celebrant

      notify(celebrant, role, today)
      User.where(id: celebrant.connection_ids).find_each { |friend| notify(friend, role, today) }
    end
  end

  private

  def notify(user, role, today)
    return if user.notifications.work_anniversary.where(notifiable: role, created_at: today.all_year).exists?

    Notification.create(user: user, actor: role.user, notifiable: role, notification_type: :work_anniversary)
  end
end
