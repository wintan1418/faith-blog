# frozen_string_literal: true

# How many "come back" emails (the weekly digest, welcome, we-missed-you) may
# leave today. The email provider allows about 300 a day in all, and on
# 3 Dec 2026 notification emails used it up and sign-up codes stopped
# arriving; this keeps those emails inside their own share and leaves the
# rest for security mail. Counted per UTC day in the cache.
module EmailBudget
  DEFAULT_PER_DAY = 150

  module_function

  def per_day = ENV.fetch("ENGAGE_EMAILS_PER_DAY", DEFAULT_PER_DAY).to_i

  def key(day = Time.now.utc.to_date) = "email_budget/#{day.iso8601}"

  # Takes one email from today's allowance: true when it may be sent.
  def take!
    return false if per_day <= 0

    # The cache starts the count at 1 on the day's first email. A cache that
    # can't count (nil) sends nothing rather than risk the allowance.
    count = Rails.cache.increment(key, 1, expires_in: 2.days)
    count.present? && count <= per_day
  rescue StandardError => e
    Rails.logger.warn("[EmailBudget] #{e.class}: #{e.message}")
    false
  end

  def used_today = Rails.cache.read(key, raw: true).to_i
end
