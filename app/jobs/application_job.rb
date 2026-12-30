class ApplicationJob < ActiveJob::Base
  # A network blip or a deadlock shouldn't lose the job: try again with growing
  # gaps (about 3s, 18s, 1.5min, 4min). If the last try still fails the error
  # goes to Rails.error and from there to the admins (ErrorAlert::Subscriber).
  #
  # A job that declares its own retry_on / discard_on for one of these wins:
  # handlers declared in the subclass are checked first, so nothing retries
  # twice. Faraday's errors are named as strings, so they only count when a gem
  # has loaded Faraday.
  TRANSIENT_ERRORS = [
    Net::OpenTimeout, Net::ReadTimeout, Errno::ECONNRESET, Errno::ECONNREFUSED, Errno::ETIMEDOUT, SocketError,
    ActiveRecord::Deadlocked, "Faraday::TimeoutError", "Faraday::ConnectionFailed"
  ].freeze
  TRANSIENT_ATTEMPTS = 5

  retry_on(*TRANSIENT_ERRORS, wait: :polynomially_longer, attempts: TRANSIENT_ATTEMPTS)

  # The record the job was about was deleted before it ran: nothing left to do.
  discard_on ActiveJob::DeserializationError

  # In production Solid Queue builds each job's concurrency key when it is
  # enqueued; the test adapter never does, so a broken key only failed live
  # (it crashed every post edit in Nov 2026). Build it in tests too, so any
  # enqueue in any test catches a key that doesn't fit the job's arguments.
  if Rails.env.test?
    before_enqueue { concurrency_key if respond_to?(:concurrency_key) && concurrency_limited? }
  end
end
