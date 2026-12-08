# frozen_string_literal: true

class InvitationsController < ApplicationController
  before_action :authenticate_user!
  member_rate_limit to: 30, within: 1.hour, only: %i[create resend], name: "invites"
  before_action :load_invite_link, only: %i[index create]

  def index
    @tab = params[:for] == "leader" ? :leader : :friend
    @leader_link = OutreachInvite.member_link_for(current_user) if @tab == :leader && current_user.can_invite_by_link?
    @invitation = current_user.sent_invitations.build
    @invitations = current_user.sent_invitations.includes(:invited_user).recent
  end

  def create
    @invitation = current_user.sent_invitations.find_or_initialize_by(email: invitation_params[:email].to_s.strip.downcase)
    @invitation.assign_attributes(invitation_params)

    if @invitation.accepted?
      @invitations = current_user.sent_invitations.includes(:invited_user).recent
      @invitation.errors.add(:email, "has already accepted your invitation")
      render :index, status: :unprocessable_entity
    elsif @invitation.persisted? && @invitation.recently_sent?
      redirect_to invitations_path, alert: "You already invited #{@invitation.email} today. You can send it again tomorrow."
    # Same answer whether or not the address already has an account, so the
    # invite form can't be used to check who's a member. (No email is sent
    # to existing members.)
    elsif !current_user.email.casecmp?(@invitation.email) && User.exists?(email: @invitation.email)
      redirect_to invitations_path, notice: "Invitation sent to #{@invitation.email}."
    elsif @invitation.save
      @invitation.deliver!
      redirect_to invitations_path, notice: "Invitation sent to #{@invitation.email}."
    else
      @invitations = current_user.sent_invitations.includes(:invited_user).recent
      render :index, status: :unprocessable_entity
    end
  end

  def resend
    invitation = current_user.sent_invitations.find(params[:id])
    if invitation.accepted?
      redirect_to invitations_path, alert: "That invitation has already been accepted."
      return
    end
    if invitation.recently_sent?
      redirect_to invitations_path, alert: "That invitation went out recently. You can resend it once a day."
      return
    end

    invitation.deliver!
    redirect_to invitations_path, notice: "Invitation resent to #{invitation.email}."
  end

  BULK_LIMIT_PER_REQUEST = 100
  BULK_LIMIT_PER_DAY     = 300

  def bulk
    raw  = params[:bulk_emails].to_s
    note = params[:bulk_message].to_s

    emails = raw.split(/[\s,;]+/).map { |e| e.to_s.strip.downcase }.reject(&:empty?).uniq

    if emails.empty?
      redirect_to invitations_path, alert: "Add at least one email address to send invites."
      return
    end

    if emails.size > BULK_LIMIT_PER_REQUEST
      redirect_to invitations_path, alert: "Too many addresses at once. Send up to #{BULK_LIMIT_PER_REQUEST} per batch."
      return
    end

    sent_today = current_user.sent_invitations.where("created_at > ?", 24.hours.ago).count
    if sent_today + emails.size > BULK_LIMIT_PER_DAY
      remaining = [ BULK_LIMIT_PER_DAY - sent_today, 0 ].max
      redirect_to invitations_path, alert: "Daily invite cap reached. You can send #{remaining} more in the next 24 hours."
      return
    end

    valid_format    = emails.select { |e| URI::MailTo::EMAIL_REGEXP.match?(e) }
    invalid_emails  = emails - valid_format
    already_users   = User.where(email: valid_format).pluck(:email)
    already_invited = current_user.sent_invitations.where(email: valid_format).pluck(:email)
    to_send         = valid_format - already_users - already_invited

    # Existing members are skipped silently and reported like a sent invite.
    sent_count = already_users.size
    to_send.each do |email|
      invitation = current_user.sent_invitations.build(email: email, message: note.presence)
      if invitation.save
        invitation.deliver!
        sent_count += 1
      end
    end

    parts = []
    parts << "Sent #{view_context.pluralize(sent_count, "invitation")}." if sent_count.positive?
    parts << "Skipped #{already_invited.size} already invited by you." if already_invited.any?
    parts << "Skipped #{invalid_emails.size} invalid (#{invalid_emails.first(3).join(", ")}#{"…" if invalid_emails.size > 3})." if invalid_emails.any?

    flash[parts.empty? ? :alert : :notice] = parts.join(" ").presence || "No invites went out."
    redirect_to invitations_path
  end

  private

  # "Invite friends": the member's personal link (/join/username), the
  # ready-to-send message and who joined through them.
  def load_invite_link
    @invite_url = join_invite_url(current_user.username)
    @invite_message = "Come join the conversation on Brethreign — a calm place to talk about work, life and faith. " \
                      "Here's my invite: #{@invite_url}"
    @invitees = current_user.invitees.active.includes(profile: { avatar_attachment: :blob })
                            .order(created_at: :desc).limit(100).to_a
    @invitee_count = current_user.invitees.active.count
    @rewarded_ids = SeedEvent.where(user_id: current_user.id, kind: "invite_joined", source_type: "User")
                             .pluck(:source_id).to_set
  end

  def invitation_params
    params.expect(invitation: [ :email, :message ])
  end
end
