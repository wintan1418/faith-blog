# frozen_string_literal: true

# A community invite opened by someone not signed in: the invite waits in
# their session, and once they are signed in (sign-up or sign-in, web or app)
# they join and land inside the community.
#
# Web: invite → sign up → check your email → back to the invite → inside.
# Apps: invite → sign up → the app opens the feed → the first page it loads
# sends them into the community (claim_pending_community_invite).
module PendingCommunityInvite
  extend ActiveSupport::Concern

  KEY = :pending_community_code

  included do
    before_action :claim_pending_community_invite, if: -> { session[KEY].present? && user_signed_in? }
  end

  private

  def remember_community_invite(community)
    session[KEY] = community.invite_code
    store_location_for(:user, community_invite_path(code: community.invite_code))
  end

  def pending_community_code = session[KEY]

  # Join, tell the owner, forget the invite. Safe to call twice.
  def join_community!(community)
    session.delete(KEY)
    membership = community.community_memberships.find_or_create_once_by!(user: current_user)
    if membership.previously_new_record? && community.owner && community.owner != current_user
      Notification.create(user: community.owner, actor: current_user, notifiable: membership, notification_type: :community_joined)
    end
    membership
  end

  def welcome_into(community)
    redirect_to community_path(community), flash: { community_welcome: true, notice: "Welcome to “#{community.name}”." }
  end

  # A remembered invite the sign-up path didn't bring back through the invite
  # link (the apps open the feed): finish it on the first page they load.
  def claim_pending_community_invite
    return unless request.get? && request.format.html?
    return if devise_controller? || controller_path.in?(%w[email_verifications communities])

    community = Community.find_by(invite_code: session.delete(KEY))
    return unless community
    return redirect_to(community_path(community)) if community.member?(current_user)

    join_community!(community)
    welcome_into(community)
  end
end
