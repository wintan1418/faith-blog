# frozen_string_literal: true

# Runs every ten minutes: reminds people about community events starting
# within the hour. Each event is reminded once.
class CommunityEventReminderJob < ApplicationJob
  queue_as :default

  def perform
    CommunityEvent.due_a_reminder.includes(:community, :rsvps).find_each(&:remind!)
  end
end
