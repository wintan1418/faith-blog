# frozen_string_literal: true

# /start/<token>: the link in an outreach email, the founder's shared link or
# a member's "invite a leader or organisation" link. Remembers which
# invitation brought the visitor, then takes them to Communities (through
# sign-up when they're new). A community they create is credited to the
# invitation. A member's link first shows newcomers a short page explaining
# Communities, and also credits the member for the sign-up.
class OutreachStartsController < ApplicationController
  SESSION_KEY = :outreach_token

  def show
    invite = OutreachInvite.find_by(token: params[:token].to_s)
    return redirect_to(communities_path) unless invite

    invite.update_column(:clicked_at, Time.current) if invite.clicked_at.nil?
    session[SESSION_KEY] = invite.token
    return redirect_to(communities_path) if user_signed_in?

    store_location_for(:user, communities_path)
    return redirect_to(new_user_registration_path) unless invite.by_member?

    @inviter = invite.sent_by if invite.sent_by&.active? && invite.sent_by.can_invite_by_link?
    InviteAttribution.remember(cookies, @inviter) if @inviter
    render :member
  end
end
