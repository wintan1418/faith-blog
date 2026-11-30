# frozen_string_literal: true

# Brevo's SMTP server sometimes doesn't answer in time (Net::OpenTimeout).
# Try again a few times with growing gaps instead of dropping the email.
Rails.application.config.after_initialize do
  ActionMailer::MailDeliveryJob.retry_on Net::OpenTimeout, Net::ReadTimeout, Errno::ECONNRESET,
                                         wait: :polynomially_longer, attempts: 5
end
