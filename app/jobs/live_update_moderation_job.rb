# frozen_string_literal: true

# Reads a Live Moment update after it's posted. Only the narrow list in
# Ai::Moderation::Leniency is taken down automatically; doubtful ones stay up
# and go to the moderators. Fails open: an AI outage never hides the wall.
class LiveUpdateModerationJob < ApplicationJob
  queue_as :moderation
  discard_on ActiveJob::DeserializationError

  def perform(update)
    return if update.removed? || update.moderated_at.present?

    result = Ai::Moderation::Reviewer.call(content: update.body, kind: "comment")
    update.update_columns(moderated_at: Time.current)
    if Ai::Moderation::Leniency.remove?(result)
      record(update, result)
      update.take_down!
    elsif Ai::Moderation::Leniency.flag?(result)
      record(update, result)
    end
  rescue StandardError => e
    Rails.logger.warn("[LiveUpdateModerationJob] fail-open for #{update&.id}: #{e.class}: #{e.message}")
  end

  private

  def record(update, result)
    AiModerationReview.from_result(reviewable: update, user: update.user, result: result, status: :flagged).save!
  rescue StandardError => e
    Rails.logger.warn("[LiveUpdateModerationJob] couldn't record review: #{e.class}: #{e.message}")
  end
end
