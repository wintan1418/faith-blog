# frozen_string_literal: true

class CommunityBreathsController < ApplicationController
  before_action :authenticate_user!
  before_action :set_community_and_require_membership!

  def create
    breath = @community.breaths.build(user: current_user, body: nested_param(:community_breath, :body))
    if breath.save
      redirect_to community_path(@community), notice: "Posted."
    else
      redirect_to community_path(@community), alert: breath.errors.full_messages.to_sentence
    end
  end

  def destroy
    breath = @community.breaths.find(params[:id])
    unless breath.user_id == current_user.id || @community.owned_by?(current_user)
      return redirect_to community_path(@community), alert: "You can only remove your own posts."
    end

    breath.destroy
    redirect_to community_path(@community), notice: "Post removed."
  end

  private

  def set_community_and_require_membership!
    @community = Community.find_by!(slug: params[:community_slug])
    redirect_to communities_path, alert: "That community is private." unless @community.member?(current_user)
  end
end
