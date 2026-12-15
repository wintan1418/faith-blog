# frozen_string_literal: true

# A community's public page (brethreign.com/g/<slug>): its name, what it is
# about, when and where it meets, and a way to ask to join. It exists only
# when the owner or an admin switches it on. Nothing said inside the
# community is shown, and nobody gets in without a leader saying yes.
class CommunityPagesController < ApplicationController
  before_action :set_community
  before_action :authenticate_user!, only: :request_join

  def show
    @member = user_signed_in? && @community.member?(current_user)
    @requested = user_signed_in? && @community.join_requests.exists?(user_id: current_user.id)
    store_location_for(:user, community_page_path(@community.slug)) unless user_signed_in?
  end

  def request_join
    return redirect_to(community_path(@community)) if @community.member?(current_user)

    request = @community.join_requests.create_with(note: params[:note].to_s.strip.first(200).presence).find_or_create_by!(user: current_user)
    if request.previously_new_record?
      @community.community_memberships.where(role: %i[owner admin]).includes(:user).find_each do |membership|
        Notification.create(user: membership.user, actor: current_user, notifiable: request, notification_type: :community_join_request)
      end
    end
    redirect_to community_page_path(@community.slug), notice: "Your request is with the leaders of #{@community.name}. You'll be told when they answer."
  end

  private

  def set_community
    @community = Community.find_by(slug: params[:slug], public_page: true)
    redirect_to(root_path, alert: "That page isn't available.") unless @community
  end
end
