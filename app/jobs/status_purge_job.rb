# frozen_string_literal: true

# Statuses last 24 hours on screen; a week after that they're deleted for
# good, photos included (config/recurring.yml).
class StatusPurgeJob < ApplicationJob
  queue_as :default

  def perform
    Status.expired_for_purge.includes(image_attachment: :blob).find_each do |status|
      status.image.purge_later if status.image.attached?
      status.destroy
    rescue StandardError => e
      Rails.logger.warn("[StatusPurgeJob] status #{status.id}: #{e.class}: #{e.message}")
    end
  end
end
