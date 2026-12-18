# frozen_string_literal: true

# Converts a new reel's upload (ReelTranscoder), gives three of its frames and
# the caption the same AI look as statuses, then publishes it. Runs on the
# bulk queue, one at a time, so conversions never crowd out the site's own work.
class ReelProcessingJob < ApplicationJob
  queue_as :bulk
  discard_on ActiveJob::DeserializationError

  def perform(reel)
    return unless reel.state_processing? && reel.source.attached?

    Dir.mktmpdir("reel-#{reel.id}-") do |dir|
      result = reel.source.open(tmpdir: dir) { |file| ReelTranscoder.new(file.path, dir: dir).call }
      attach(reel, result)
      reel.update!(state: :ready, duration_ms: result.duration_ms, width: result.width, height: result.height)
      moderate(reel, result.check)
    end
    reel.source.purge_later
  rescue ReelTranscoder::Failed => e
    reel.update_columns(state: Reel.states[:failed], failure_reason: e.message, updated_at: Time.current)
  end

  private

  def attach(reel, result)
    base = "reel-#{reel.id}"
    reel.video.attach(io: File.open(result.hd), filename: "#{base}.mp4", content_type: "video/mp4", identify: false)
    reel.video_small.attach(io: File.open(result.sd), filename: "#{base}-sd.mp4", content_type: "video/mp4", identify: false)
    reel.poster.attach(io: File.open(result.poster), filename: "#{base}.jpg", content_type: "image/jpeg")
  end

  # Same rule as statuses: only the narrow Leniency list comes down at once;
  # anything else the AI doubts stays up and goes to the moderators' queue.
  def moderate(reel, check_path)
    return if reel.user.moderation_exempt?

    verdict = review(reel, check_path)
    return unless verdict

    if Ai::Moderation::Leniency.remove?(verdict)
      record(reel, verdict)
      reel.update_columns(moderation_status: Reel.moderation_statuses[:blocked])
      reel.remove!
    elsif Ai::Moderation::Leniency.flag?(verdict)
      record(reel, verdict)
    end
  rescue StandardError => e
    Rails.logger.warn("[ReelProcessingJob] moderation fail-open for reel #{reel.id}: #{e.class}: #{e.message}")
  end

  def review(reel, check_path)
    blob = ActiveStorage::Blob.create_and_upload!(io: File.open(check_path), filename: "reel-#{reel.id}-frames.jpg",
                                                  content_type: "image/jpeg")
    text = Ai::Moderation::Reviewer.call(content: reel.caption, kind: "reel") if reel.caption.present?
    picture = ImageModeration.review([ blob ], kind: "reel", context: reel.caption)
    ImageModeration.worse(text, picture)
  ensure
    blob&.purge_later
  end

  def record(reel, verdict)
    AiModerationReview.from_result(reviewable: reel, user: reel.user, result: verdict, status: :flagged).save!
  rescue StandardError => e
    Rails.logger.warn("[ReelProcessingJob] couldn't record review: #{e.class}: #{e.message}")
  end
end
