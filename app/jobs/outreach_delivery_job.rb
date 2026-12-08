# frozen_string_literal: true

# Sends one outreach invite and records how it went (sent, or failed with the
# reason). An address that opted out after it was queued is skipped.
class OutreachDeliveryJob < ApplicationJob
  queue_as :default

  def perform(invite)
    return unless invite.queued?
    return invite.update!(status: :failed, failure: "Opted out before sending") if invite.opted_out?

    OutreachMailer.with(invite: invite).invite.deliver_now
    invite.update!(status: :sent, sent_at: Time.current, failure: nil)
  rescue StandardError => e
    invite&.update_columns(status: OutreachInvite.statuses[:failed], failure: "#{e.class}: #{e.message}".first(250), updated_at: Time.current)
    Rails.logger.error("[outreach] invite #{invite&.id} failed: #{e.class}: #{e.message}")
  end
end
