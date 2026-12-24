# frozen_string_literal: true

# Every few minutes: sends any scheduled chat message that is due but whose
# job never ran (lost in a deploy or a queue hiccup).
class ScheduledMessagesSweepJob < ApplicationJob
  queue_as :default

  def perform
    ScheduledMessage.due.where(send_at: ..1.minute.ago).find_each(&:deliver!)
  end
end
