# frozen_string_literal: true

# Every 10 minutes: members whose quiet hours have just ended get one summary
# of the pushes and emails that waited (see QuietHoursSummary).
class QuietHoursSummaryJob < ApplicationJob
  queue_as :fanout

  def perform(now = Time.current)
    user_ids = Notification.held_for_quiet_hours.distinct.pluck(:user_id)
    User.where(id: user_ids).find_each do |user|
      next if user.in_quiet_hours?(now)

      QuietHoursSummary.new(user).deliver!
    rescue StandardError => e
      Rails.logger.error("[quiet hours] summary for user #{user.id} failed: #{e.class}: #{e.message}")
    end
  end
end
