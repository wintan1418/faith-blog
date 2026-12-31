# frozen_string_literal: true

# /wrapped: Year One, a member's 2026 on Brethreign as a story to tap through
# (YearRecap counts it, Wrapped says which year). Members only: it is their
# own year. The last slide's card can go straight onto their Status.
class WrappedController < ApplicationController
  before_action :authenticate_user!
  member_rate_limit to: 12, within: 1.hour, only: :share_status, name: "wrapped-status",
                    message: "You've shared a lot in the last hour. Try again in a little while."

  def show
    @recap = YearRecap.for(current_user)
    @platform = YearRecap::Platform.totals
    @thank = @recap.thank_candidates
    current_user.dismiss_card!(Wrapped::CARD_KEY) # opened: the feed card has done its job
  end

  # Same shape as ChristmasController#share_status: the page posts the card
  # the browser drew (1080x1920) and asks for JSON, so a refusal comes back as
  # a message it can show.
  def share_status
    image = card_image
    return share_refused("Couldn't draw your card. Please try again.") unless image

    status = current_user.statuses.build(kind: :photo, audience: :followers, image_width: image.width,
                                         image_height: image.height, placeholder: image.placeholder)
    status.image.attach(io: image.io, filename: "year-one-#{Wrapped.year}.webp", content_type: image.content_type)
    return share_refused(status.errors.full_messages.to_sentence.presence || "Couldn't post your status. Please try again.") unless status.save

    message = "Shared to your Status ✓"
    url = status_viewer_path(current_user.username, status: status.id)
    respond_to do |format|
      format.json { render json: { ok: true, url: url, message: message } }
      format.html { redirect_to url, notice: message }
    end
  end

  private

  def share_refused(message)
    respond_to do |format|
      format.json { render json: { ok: false, error: message }, status: :unprocessable_entity }
      format.html { redirect_to wrapped_path, alert: message }
    end
  end

  def card_image
    upload = params[:image]
    return nil unless upload.respond_to?(:path)

    StatusImage.process(upload)
  rescue StatusImage::Invalid
    nil
  end
end
