# frozen_string_literal: true

# Sends one scheduled chat message at its time. If the time was changed
# since this job was queued, deliver! sees it isn't due yet and does nothing;
# the edit queued its own job.
class SendScheduledMessageJob < ApplicationJob
  queue_as :realtime

  def perform(scheduled_message_id)
    ScheduledMessage.find_by(id: scheduled_message_id)&.deliver!
  end
end
