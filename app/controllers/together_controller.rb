# frozen_string_literal: true

# /together: 21 Days Together. Anyone can look; members take part. Opening
# the page ticks off any day the member has already done (Together.sync!).
# Admins see the campaign before it opens with ?preview=N (N = the day).
class TogetherController < ApplicationController
  before_action :authenticate_user!, only: :done
  member_rate_limit to: 30, within: 10.minutes, only: :done, name: "together"

  def show
    @preview = preview_day
    @today = @preview || Together.day_today
    @open_through = @preview || Together.open_through
    @day = params[:day].to_i
    @day = (@today.positive? ? @today : [ @open_through, 1 ].max) unless @day.between?(1, [ @open_through, 1 ].max)
    newly = user_signed_in? && @open_through.positive? ? Together.sync!(current_user, upto: @open_through, preview: @preview.present?) : []
    @done = Together.done_days(current_user).select { |n| n <= [ @open_through, 1 ].max } # not days an admin preview ticked early
    @stage = if @preview || Together.live? then :live
    elsif Together.over? then :over
    else :before
    end
    # The Done screen: straight after the Done button, or when this visit is
    # what ticked the day off (they did it elsewhere and came back).
    @fresh = @done.include?(@day) && (params[:done].present? || newly.include?(@day))
    unless @done.include?(@day)
      @progress = Together.progress(current_user, Together.day(@day), preview: @preview.present?)
      @steps = Together.steps(current_user, Together.day(@day), preview: @preview.present?)
    end
    @streak = Together.streak(@done, @today.positive? ? @today : Together::DAYS)
    @people = Together.people_in
    @people_today = Together.people_done(@today) if @today.positive?
    @ref = ShareReferral.ref_for(user_signed_in? ? current_user : nil, nil)
  end

  # The Done button, for days we can't see from what the member did.
  def done
    preview = preview_day
    open_through = preview || Together.open_through
    day = Together.day(params[:day])
    if day&.manual? && day.number <= open_through
      Together.mark!(current_user, day.number, how: "manual")
      UserBadge.check!(current_user)
      redirect_to together_path(day: day.number, done: 1, preview: preview, anchor: "today"), notice: "Day #{day.number} done. Now share your card."
    else
      redirect_to together_path(preview: preview), alert: "That day isn't open yet."
    end
  end

  private

  def preview_day
    return unless user_signed_in? && (current_user.admin? || current_user.super_admin?)

    n = params[:preview].to_i
    n if n.between?(1, Together::DAYS)
  end
end
