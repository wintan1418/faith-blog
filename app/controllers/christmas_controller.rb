# frozen_string_literal: true

# /christmas: the Christmas 2026 countdown. Open to guests. Days so far can be
# revisited (?day=2026-12-10); days still to come stay wrapped. Members can
# put today's card on their Status in one tap.
class ChristmasController < ApplicationController
  before_action :authenticate_user!, only: :share_status
  # Sharing again replaces today's card, so a few retries are harmless.
  member_rate_limit to: 12, within: 1.hour, only: :share_status, name: "christmas-status",
                    message: "You've shared a lot in the last hour. Try again in a little while."

  def show
    @today = Christmas2026.today
    @days = Christmas2026.days
    @current = Christmas2026.current(@today)
    picked = Christmas2026.day_for(Date.iso8601(params[:day].to_s)) rescue nil
    @day = picked && Christmas2026.unlocked?(picked, @today) ? picked : (@current || @days.first)
    @preview = @current.nil? # before 9 Dec: the first day shows as a preview
    mark_seen if user_signed_in? && @current
  end

  # The page posts this with fetch and asks for JSON, so every outcome, a
  # refusal included, comes back as a message it can show (a redirect would
  # be followed silently and its flash lost). Without JavaScript: redirects.
  def share_status
    day = Christmas2026.current
    return share_refused("The Christmas countdown starts on 9 December.") unless day
    return share_refused("Christmas has been put away for this year. Thanks for sharing the season with us.") unless Christmas2026.sharing?

    previous = Christmas2026.todays_statuses(current_user, day).to_a
    status = Christmas2026.build_status(current_user, day, image: card_image)
    return share_refused(status.errors.full_messages.to_sentence.presence || "Couldn't post your status. Please try again.") unless status.save

    # One Christmas card at a time: sharing again replaces today's.
    previous.each { |old| old.image.purge_later if old.image.attached?; old.destroy }
    message = previous.any? ? "Updated your Status ✓" : "Shared to your Status ✓"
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
      format.html { redirect_to christmas_path, alert: message }
    end
  end

  # The day card picture the browser drew (a 1080x1920 PNG), re-encoded and
  # stripped like every status photo. Missing or unreadable: a text status instead.
  def card_image
    upload = params[:image]
    return nil unless upload.respond_to?(:path)

    StatusImage.process(upload)
  rescue StatusImage::Invalid
    nil
  end

  # The feed's "Happening now" dot clears once you've opened today's day.
  # One key, replaced each day, so it never pushes older cards out of the list.
  def mark_seen
    key = Christmas2026.seen_key(@today)
    return if current_user.dismissed_cards.include?(key)

    kept = current_user.dismissed_cards.reject { |k| k.start_with?(Christmas2026::SEEN_PREFIX) }
    current_user.update_column(:dismissed_cards, kept + [ key ])
  end
end
