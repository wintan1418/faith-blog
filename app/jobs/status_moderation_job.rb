# frozen_string_literal: true

# A status's words and photo get the same AI look as messages and breaths.
# Only the narrow list in Ai::Moderation::Leniency is taken down at once
# (sexual content, child safety, credible threats, clear scams); anything
# else the AI doubts stays up and goes to the moderators' queue.
class StatusModerationJob < ApplicationJob
  queue_as :moderation
  discard_on ActiveJob::DeserializationError

  IMAGE_READ_ATTEMPTS = 5

  retry_on ImageModeration::Unreadable, wait: :polynomially_longer, attempts: IMAGE_READ_ATTEMPTS do |_job, error|
    Rails.logger.error("[StatusModerationJob] photo unchecked after #{IMAGE_READ_ATTEMPTS} attempts: #{error.message}")
  end

  def perform(status)
    return if status.removed_at || status.moderated_at

    result = review(status)
    status.update_columns(moderated_at: Time.current)
    if Ai::Moderation::Leniency.remove?(result)
      record(status, result)
      status.remove!
    elsif Ai::Moderation::Leniency.flag?(result)
      record(status, result)
    end
  rescue ImageModeration::Unreadable
    raise
  rescue StandardError => e
    Rails.logger.warn("[StatusModerationJob] fail-open for status #{status&.id}: #{e.class}: #{e.message}")
  end

  private

  def review(status)
    text = Ai::Moderation::Reviewer.call(content: status.body, kind: "status") if status.body.present?
    picture = ImageModeration.review([ status.image.attachment ], kind: "status", context: status.body, strict: true) if status.image.attached?
    ImageModeration.worse(text, picture) ||
      Ai::Moderation::Result.new(safe: true, severity: "none", categories: [], score: 0.0, summary: "", recommended_action: "allow")
  end

  def record(status, result)
    AiModerationReview.from_result(reviewable: status, user: status.user, result: result, status: :flagged).save!
  rescue StandardError => e
    Rails.logger.warn("[StatusModerationJob] couldn't record review: #{e.class}: #{e.message}")
  end
end
