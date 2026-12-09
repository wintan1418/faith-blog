# frozen_string_literal: true

# /christmas: the Christmas 2026 countdown. Open to guests. Days so far can be
# revisited (?day=2026-12-10); days still to come stay wrapped. Members can
# put today's card on their Status in one tap.
class ChristmasController < ApplicationController
  before_action :authenticate_user!, only: :share_status
  member_rate_limit to: 5, within: 1.hour, only: :share_status, name: "christmas-status"

  def show
    @today = Christmas2026.today
    @days = Christmas2026.days
    @current = Christmas2026.current(@today)
    picked = Christmas2026.day_for(Date.iso8601(params[:day].to_s)) rescue nil
    @day = picked && Christmas2026.unlocked?(picked, @today) ? picked : (@current || @days.first)
    @preview = @current.nil? # before 9 Dec: the first day shows as a preview
    mark_seen if user_signed_in? && @current
  end

  def share_status
    day = Christmas2026.current
    return redirect_to(christmas_path, alert: "The Christmas countdown starts on 9 December.") unless day

    image = card_image
    status = Christmas2026.build_status(current_user, day, image: image)
    if status.save
      redirect_to status_viewer_path(current_user.username, status: status.id), notice: "Today's Christmas card is on your Status for 24 hours. 🎄"
    else
      redirect_to christmas_path, alert: status.errors.full_messages.to_sentence.presence || "Couldn't post your status."
    end
  end

  private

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
