# frozen_string_literal: true

# Sends errors reported to Rails.error (a job that failed its last try, a
# crash outside a page, Rails.error.report(..., severity: :error)) to the
# admins through ErrorAlert. Registered in config/initializers/error_alerts.rb.
#
# Page crashes already alert from the process_action hook in that initializer
# (with the page's path), so errors raised inside a controller are left to it.
# Warnings and info reports (Rails.error.handle, report(handled: true)) are
# logged by Rails and don't page anyone.
module ErrorAlert
  class Subscriber
    # Past this many alerts in one window, a storm of different errors goes
    # quiet until the window ends (the log still has every one).
    STORM_LIMIT = 20
    STORM_WINDOW = 15.minutes

    def report(error, handled:, severity:, context:, source: nil)
      return unless alertable?(error, handled: handled, severity: severity, context: context)
      return if storm?

      where = Array(error.backtrace).find { |line| line.include?("/app/") }.to_s.sub(%r{\A.*?/app/}, "app/")
      job = context[:job]
      label = job ? job.class.name : source.to_s.presence || "app"
      ErrorAlert.notify(
        key: "#{error.class}|#{where.presence || label}",
        title: "#{label} failed (#{error.class.name.demodulize})",
        detail: [
          ("Job: #{job.class.name} (#{job.job_id}, try #{job.executions})" if job),
          "Source: #{source}",
          "Error: #{error.class}: #{error.message.to_s.truncate(500)}",
          "Where: #{where.presence || "(no app frame)"}",
          "Time: #{Time.current.utc.iso8601}"
        ].compact.join("\n")
      )
    rescue StandardError => e
      Rails.logger.error("[ErrorAlert::Subscriber] #{e.class}: #{e.message}")
    end

    private

    def alertable?(error, handled:, severity:, context:)
      return false if handled && severity != :error
      return false if context[:controller] # the page-crash hook has it, with the path
      return false if context[:job].is_a?(ErrorAlertJob) # an alert about alerts would loop
      return true if context[:job]

      # Outside a job (Rack middleware, the executor): only what would be a 500.
      ActionDispatch::ExceptionWrapper.status_code_for_exception(error.class.name) >= 500
    end

    def storm?
      bucket = Time.current.to_i / STORM_WINDOW.to_i
      count = Rails.cache.increment("error_alert:storm:#{bucket}", 1, expires_in: STORM_WINDOW * 2) || 1
      count > STORM_LIMIT
    end
  end
end
