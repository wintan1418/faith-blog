class ApplicationMailer < ActionMailer::Base
  default from: -> { Rails.application.credentials.dig(:smtp, :from) || ENV.fetch("MAILER_FROM", "Brethreign <noreply@brethreign.com>") }
  layout "mailer"

  # Which emails actually leave, set by EMAIL_MODE:
  #   "security" (production default): only what keeps accounts working and
  #     safe — sign-up and sign-in codes, password reset, security alerts —
  #     plus the team's own alerts and payment receipts. Everything else
  #     (notifications, welcome, digest, broadcasts, invitations, surveys,
  #     waitlist) stays in the app and push notifications. On Dec 3 2026 the
  #     notification emails used up the provider's daily allowance and
  #     sign-up codes stopped arriving.
  #   "all": every email, as before.
  # OutreachMailer: one founder email at a time, sent by hand from the admin
  # (30 an hour at most), so it can't drain the daily allowance.
  ESSENTIAL_MAILERS = %w[AccountSecurityMailer Devise::Mailer AdminAlertMailer DonationMailer OutreachMailer].freeze
  # The emails that bring members back. Under "security" they still go out,
  # but only within a daily allowance (EmailBudget, ENGAGE_EMAILS_PER_DAY,
  # 150 by default) so they can never crowd out the sign-up codes again.
  # Per-reply notification emails stay held: those were the flood.
  ENGAGE_MAILERS = %w[WeeklyDigestMailer WelcomeMailer WinBackMailer].freeze

  def self.email_mode = ENV.fetch("EMAIL_MODE", Rails.env.production? ? "security" : "all")
  def self.essential?(mailer_name) = email_mode == "all" || ESSENTIAL_MAILERS.include?(mailer_name)

  after_action :hold_unless_essential

  private

  def hold_unless_essential
    return if ApplicationMailer.essential?(self.class.name)
    # A mailer that chose not to send (opted out, nothing to say) takes nothing.
    return if message.to.blank?
    return if ENGAGE_MAILERS.include?(self.class.name) && EmailBudget.take!

    message.perform_deliveries = false
    Rails.logger.info("[mail] held #{self.class.name}##{action_name} (EMAIL_MODE=#{ApplicationMailer.email_mode})")
  end
end
