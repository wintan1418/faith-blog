# frozen_string_literal: true

# Every 10 minutes and after each deploy: open the main pages (SiteHealthCheck).
class SiteHealthCheckJob < ApplicationJob
  queue_as :default
  # One run at a time. Each run signs the monitor in with a fresh password, which
  # signs out any run still going: on 21 Dec 2026 the after-deploy check and the
  # 10-minute check overlapped and reported 8 healthy pages as "signed the reader out".
  limits_concurrency to: 1, key: ->(*) { "site_health_check" }, duration: 5.minutes

  def perform
    failures = SiteHealthCheck.call
    Rails.logger.info("[SiteHealthCheck] #{failures.empty? ? 'all pages fine' : "#{failures.size} failing: #{failures.map(&:path).join(', ')}"}")
  end
end
