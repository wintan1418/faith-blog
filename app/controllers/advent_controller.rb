# frozen_string_literal: true

# /advent: the Advent calendar; doors open one a day. Guests see the calendar
# and today's verse; the carol, the kind act and sharing are for members, so a
# guest who arrives from a shared door is asked to join (and comes back here).
class AdventController < ApplicationController
  def show
    @opened = Advent.opened_through
    @opened = 24 if current_user&.admin? && params[:preview].present?
    @day = params[:day].to_i.clamp(0, 24)
    @day = [ @opened, 24 ].min if @day.zero? || @day > @opened
    @door = Advent.door(@day) if @day.positive?
    remember_guest unless user_signed_in?
  end

  private

  # Credit the member whose link brought them, and send them back to this door
  # after they join or sign in.
  def remember_guest
    ShareReferral.capture(cookies: cookies, post: nil, ref: params[:ref], ip: request.remote_ip) if params[:ref].present?
    store_location_for(:user, advent_path(day: @day.positive? ? @day : nil)) if request.get?
  end
end
