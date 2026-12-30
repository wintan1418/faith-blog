# frozen_string_literal: true

# Nightly: notifications don't need keeping forever. Read ones go after 90
# days, unread ones after a year (nobody is coming back for those). Deleted in
# batches so the table isn't locked and the nightly run stays gentle.
class NotificationsPruneJob < ApplicationJob
  queue_as :bulk

  READ_KEEP = 90.days
  UNREAD_KEEP = 365.days
  BATCH_SIZE = 5_000

  def perform
    read = prune(Notification.where.not(read_at: nil).where(created_at: ...READ_KEEP.ago))
    unread = prune(Notification.where(read_at: nil).where(created_at: ...UNREAD_KEEP.ago))
    Rails.logger.info("[NotificationsPrune] removed #{read} read and #{unread} unread notifications")
  end

  private

  def prune(scope)
    removed = 0
    scope.in_batches(of: BATCH_SIZE) do |batch|
      removed += batch.delete_all
      sleep 0.1 unless Rails.env.test? # let other queries in between batches
    end
    removed
  end
end
