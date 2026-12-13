# frozen_string_literal: true

# The owner pastes a list of email addresses and everyone gets the join link.
class CommunityInvitesController < ApplicationController
  before_action :authenticate_user!

  def create
    community = Community.find_by!(slug: params[:community_slug])
    return redirect_to(communities_path, alert: "That community is private.") unless community.member?(current_user)
    return redirect_to(community_path(community), alert: "Only the community owner can send email invites.") unless community.owned_by?(current_user)

    result = CommunityEmailInvite.send_batch(community: community, inviter: current_user,
                                             text: nested_param(:community_invite, :emails), note: nested_param(:community_invite, :note))
    parts = []
    parts << "#{helpers.pluralize(result.sent, "invite")} sent" if result.sent.positive?
    parts << "#{result.skipped} already invited or already a member" if result.skipped.positive?
    parts << "#{result.invalid} not a valid address" if result.invalid.positive?
    parts << "#{result.over_limit} held back (daily limit of #{CommunityEmailInvite::DAILY_LIMIT})" if result.over_limit.positive?
    message = parts.presence&.join(", ")&.concat(".") || "Paste at least one email address."
    redirect_to community_path(community, anchor: "cm-invite"), (result.sent.positive? ? :notice : :alert) => message
  end
end
