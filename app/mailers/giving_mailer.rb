# frozen_string_literal: true

# Gifts sent by Venmo or transfer: admins hear when one is reported, and the
# giver gets a thank-you and receipt once it's confirmed.
class GivingMailer < ApplicationMailer
  def reported(gift)
    @gift = gift
    admins = ErrorAlert.recipients.to_a.map(&:email)
    return if admins.empty?

    mail(to: admins, subject: "[Brethreign] Gift reported: #{gift.display_amount} by #{gift.via_label}")
  end

  def thank_you(gift)
    @gift = gift
    @first_name = gift.name.to_s.split.first
    @progress = GivingGift.progress(gift.phase)
    mail(to: gift.email, subject: "Thank you for your gift to Brethreign")
  end
end
