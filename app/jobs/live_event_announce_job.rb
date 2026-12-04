# frozen_string_literal: true

# Tells every member a Live Moment is on: an alert in their notifications and
# a push on their phone, linking to the live page. Once per member per event.
class LiveEventAnnounceJob < ApplicationJob
  queue_as :bulk
  discard_on ActiveJob::DeserializationError

  def perform(event)
    return if event.ended?

    told = Notification.where(notification_type: :live_event, notifiable: event).select(:user_id)
    LandingNumbers.members_scope.where.not(email: SiteHealthCheck::EMAIL).where.not(id: told).find_each do |user|
      Notification.create(user: user, notifiable: event, notification_type: :live_event)
    end
  end
end
