# frozen_string_literal: true

# Safety net for the async moderation gate.
#
# Publish-first flow: a breath goes live at create and AiModerationGateJob
# classifies it in the background. If that job is ever lost — worker restart
# mid-deploy, a crash before Solid Queue persisted it, or a stretch where no
# worker was running at all — the post would stay unclassified (or, for
# legacy posts, stuck hidden in :pending_review) and never surface on the
# moderation board.
#
# This sweep re-enqueues the gate for posts the AI has never looked at.
# AiModerationGateJob is idempotent (it no-ops once a review is settled) and
# fail-open (an unavailable AI provider releases rather than holds), so
# re-running it can only move posts forward.
#
# A post the AI already reviewed is never re-enqueued, even when it is still
# held with its review pending: that one waits for a moderator, and asking
# the AI again every run (every 5 minutes, forever) only burned AI calls.
# Anything older than WINDOW is left to the admin board's "stuck" list.
# Comments get the same safety net (see the end of #perform).
class ModerationBacklogSweepJob < ApplicationJob
  queue_as :moderation

  GRACE  = 10.minutes
  WINDOW = 7.days # don't trawl all of history for unclassified legacy posts

  def perform
    # Live or held, the same rule: published in the window, never reviewed.
    Post.where(status: :published)
        .where(created_at: WINDOW.ago..GRACE.ago)
        .where.missing(:ai_moderation_review)
        .pluck(:id)
        .each { |id| AiModerationGateJob.perform_later(id) }

    # Comments are gated the same way (CommentModerationGateJob, publish-first);
    # one whose job was lost would otherwise stay live with no AI look.
    Comment.active
           .where(created_at: WINDOW.ago..GRACE.ago)
           .where.missing(:ai_moderation_review)
           .pluck(:id)
           .each { |id| CommentModerationGateJob.perform_later(id) }
  end
end
