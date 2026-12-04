# frozen_string_literal: true

# Async AI moderation gate for comments and replies, the comment twin of
# AiModerationGateJob. Publish-first: the comment is live the moment it's
# posted (the cheap CleanLanguage word filter still runs before saving), and
# this job classifies it in the background. When the AI says remove, the
# comment is hidden (blocked), the alerts it caused are withdrawn so nobody is
# sent to a hidden comment, and the author is told.
#
# Fail-open like posts: CommentGatekeeper turns any AI/network error into an
# :allow verdict with no result, so a flaky provider never hides a comment.
class CommentModerationGateJob < ApplicationJob
  queue_as :moderation

  DELAY = 10.seconds
  limits_concurrency to: 1, key: ->(comment_id, *) { "comment-#{comment_id}" }, duration: 5.minutes

  discard_on ActiveJob::DeserializationError

  # recheck: the author edited a comment. The new words get the same look, but
  # a recheck only ever tightens; it never releases a comment a moderator or an
  # earlier review stopped.
  def perform(comment_id, recheck: false)
    comment = Comment.find_by(id: comment_id)
    return unless comment
    return if comment.deleted?
    # First look only once: a settled review means the AI or a moderator
    # already decided this comment.
    return if !recheck && comment.ai_moderation_review.present?

    verdict = Ai::Moderation::CommentGatekeeper.call(comment: comment)
    persist(verdict, comment) if !recheck || !verdict.allow?

    return unless verdict.block? || verdict.hold?
    return unless comment.moderation_approved? # already hidden: as strict as it gets

    hide!(comment, verdict)
    Ai::Moderation::RiskScorer.call(user: comment.user) if comment.user
  end

  private

  def persist(verdict, comment)
    verdict.persist_review!(comment)
  rescue StandardError => e
    # The audit row must never stop the decision.
    Rails.logger.error("[CommentModerationGateJob] persist_review failed for comment #{comment.id}: #{e.class}: #{e.message}")
  end

  def hide!(comment, verdict)
    status = verdict.block? ? :blocked : :pending_review
    # update! would re-run validations and the mention callbacks; this is a
    # status flip only. Seeds are settled by hand for the same reason.
    comment.update_columns(
      moderation_status: Comment.moderation_statuses.fetch(status.to_s),
      moderation_blocked_reason: verdict.block? ? verdict.reason : nil,
      updated_at: Time.current
    )
    comment.moderation_status = status
    Seeds.revoke_comment(comment)

    # The post author, replied-to member, thread voices and @mentions were
    # alerted when it went live; don't send them to a comment they can't see.
    alerts = Notification.where(notifiable: comment)
    alerted = User.where(id: alerts.distinct.pluck(:user_id)).to_a
    alerts.delete_all
    alerted.each { |user| refresh_badge(user) }
    notify_author(comment) if verdict.block?
  end

  # The unread count in their header drops with the withdrawn alert.
  def refresh_badge(user)
    user.broadcast_unread_counts
  rescue StandardError => e
    Rails.logger.warn("[CommentModerationGateJob] badge refresh failed: #{e.class}: #{e.message}")
  end

  def notify_author(comment)
    return unless comment.user

    Notification.create(user: comment.user, notifiable: comment, notification_type: :content_removed)
  rescue StandardError => e
    Rails.logger.warn("[CommentModerationGateJob] notify failed: #{e.class}: #{e.message}")
  end
end
