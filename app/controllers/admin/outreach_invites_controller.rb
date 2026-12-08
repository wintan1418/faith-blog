# frozen_string_literal: true

# Admin → Outreach: write a founder invitation to one organisation, preview
# it, send it. One at a time, never in bulk; opted-out addresses are refused
# and the same address can't be emailed twice in 30 days without saying so.
class Admin::OutreachInvitesController < ApplicationController
  before_action :authenticate_admin!
  before_action :authenticate_super_admin!, only: :create_link
  before_action :set_invite, only: %i[show edit update destroy send_now]
  member_rate_limit to: 30, within: 1.hour, only: :send_now, name: "outreach-send",
                    message: "That's 30 invitations this hour. Please wait a little before sending more."
  layout "admin"

  def index
    @invites = OutreachInvite.listed.includes(:community, :sent_by).recent.limit(200)
    @founder_link = OutreachInvite.founder_link_for(current_user) if current_user.super_admin?
    @host = Rails.application.config.action_mailer.default_url_options&.dig(:host) || "brethreign.com"
  end

  # "Make a link for one organisation": a tracked start link to copy or share
  # (no email). It shows straight away with its own share buttons.
  def create_link
    link = OutreachInvite.new(params.expect(outreach_invite: %i[organisation_name contact_name kind])
                                     .merge(sent_by: current_user, channel: :link, status: :sent, sent_at: Time.current))
    link.kind = :organisation if link.kind.blank?
    if link.save
      redirect_to admin_outreach_invites_path(made: link.id, anchor: "made-link"), notice: "Link ready for #{link.organisation_name}."
    else
      redirect_to admin_outreach_invites_path, alert: link.errors.full_messages.to_sentence
    end
  end

  def new
    @invite = OutreachInvite.with_template(sent_by: current_user)
  end

  def create
    @invite = OutreachInvite.new(invite_params.merge(sent_by: current_user, status: :draft))
    if @invite.save
      redirect_to admin_outreach_invite_path(@invite), notice: "Saved. Check the preview, then send."
    else
      render :new, status: :unprocessable_entity
    end
  end

  # The preview, with the Send button.
  def show
    @host = Rails.application.config.action_mailer.default_url_options&.dig(:host) || "brethreign.com"
  end

  def edit
    redirect_to admin_outreach_invite_path(@invite), alert: "This one has already gone out." unless @invite.sendable?
  end

  def update
    return redirect_to(admin_outreach_invite_path(@invite), alert: "This one has already gone out.") unless @invite.sendable?

    if @invite.update(invite_params)
      redirect_to admin_outreach_invite_path(@invite), notice: "Updated. Check the preview, then send."
    else
      render :edit, status: :unprocessable_entity
    end
  end

  def destroy
    if @invite.draft? || @invite.failed?
      @invite.destroy
      redirect_to admin_outreach_invites_path, notice: "Deleted."
    else
      redirect_to admin_outreach_invite_path(@invite), alert: "Sent invitations are kept for the record."
    end
  end

  def send_now
    if !@invite.sendable?
      redirect_to admin_outreach_invite_path(@invite), alert: "This one has already gone out."
    elsif @invite.opted_out?
      redirect_to admin_outreach_invite_path(@invite), alert: "#{@invite.email} asked not to be emailed. It can't be sent."
    elsif @invite.recently_sent_elsewhere? && params[:send_again] != "1"
      redirect_to admin_outreach_invite_path(@invite),
                  alert: "#{@invite.email} was sent an invitation in the last 30 days. Tick “Send again anyway” to send it."
    else
      @invite.update!(status: :queued, sent_at: Time.current, sent_by: current_user, failure: nil)
      OutreachDeliveryJob.perform_later(@invite)
      redirect_to admin_outreach_invites_path, notice: "Sending to #{@invite.organisation_name} (#{@invite.email})."
    end
  end

  private

  def set_invite
    @invite = OutreachInvite.find(params[:id])
  end

  def invite_params
    params.expect(outreach_invite: %i[organisation_name contact_name email kind subject body])
  end
end
