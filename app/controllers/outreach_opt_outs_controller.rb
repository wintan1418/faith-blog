# frozen_string_literal: true

# /outreach/opt-out/<token>: "don't email me again". The GET asks, the POST
# records it (a GET must never change anything: link checkers follow them).
class OutreachOptOutsController < ApplicationController
  before_action :set_invite

  def show
    @done = OutreachOptOut.opted_out?(@invite.email)
  end

  def create
    OutreachOptOut.find_or_create_by!(email: @invite.email.downcase) { |o| o.outreach_invite = @invite }
    redirect_to outreach_opt_out_path(token: @invite.token), notice: "Done. We won't email you again."
  rescue ActiveRecord::RecordNotUnique
    redirect_to outreach_opt_out_path(token: @invite.token), notice: "Done. We won't email you again."
  end

  private

  def set_invite
    @invite = OutreachInvite.find_by(token: params[:token].to_s)
    redirect_to root_path, alert: "That link is no longer valid." unless @invite
  end
end
