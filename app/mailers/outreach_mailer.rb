# frozen_string_literal: true

# The founder's community invitation to one organisation (Admin → Outreach).
# Replies go to the admin who sent it.
class OutreachMailer < ApplicationMailer
  def invite
    @invite = params.fetch(:invite)
    @host = Rails.application.config.action_mailer.default_url_options&.dig(:host) || "brethreign.com"
    @body = @invite.rendered_body(host: @host)
    @start_url = @invite.start_url(host: @host)
    @opt_out_url = @invite.opt_out_url(host: @host)
    @poster_url = "https://#{@host}/outreach/bring-your-community.jpg"

    mail to: @invite.email,
         reply_to: @invite.sent_by&.email.presence,
         subject: @invite.subject
  end
end
