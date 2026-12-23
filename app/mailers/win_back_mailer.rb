# frozen_string_literal: true

# "We missed you": the short email that goes with a WinBackNudge.
# Held under EMAIL_MODE=security like the other community emails.
class WinBackMailer < ApplicationMailer
  def we_missed_you
    @nudge = params.fetch(:nudge)
    @user = @nudge.user
    return if @user.email_notifications_enabled == false || @user.card_dismissed?(WinBack::OPT_OUT_KEY)

    @host = Rails.application.config.action_mailer.default_url_options&.dig(:host) || "brethreign.com"
    @items = Array(@nudge.items)
    @open_url = "https://#{@host}#{@nudge.path}"
    @settings_url = "https://#{@host}/settings/notifications/edit"
    headers["List-Unsubscribe"] = "<#{@settings_url}>"
    mail to: @user.email, subject: @nudge.subject_for(@user)
  end
end
