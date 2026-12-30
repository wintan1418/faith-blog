# frozen_string_literal: true

# Saturdays at 5pm Lagos (config/recurring.yml): the weekly inbox message with
# three conversations to join, for members who have gone quiet.
class ConversationsNudgeJob < ApplicationJob
  queue_as :fanout

  def perform
    sent = ConversationsNudge.deliver!
    Rails.logger.info("[conversations nudge] sent #{sent}")
  end
end
