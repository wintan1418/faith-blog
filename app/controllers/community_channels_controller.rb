# frozen_string_literal: true

class CommunityChannelsController < ApplicationController
  before_action :authenticate_user!
  before_action :set_community_and_require_membership!

  before_action :require_owner!

  def create
    channel = @community.channels.build(name: nested_param(:community_channel, :name).to_s.strip, position: @community.channels.count)
    if channel.save
      redirect_to community_path(@community, channel: channel.slug), notice: "Channel added."
    else
      redirect_to community_path(@community), alert: channel.errors.full_messages.to_sentence
    end
  end

  # Posts in a removed channel stay, in General.
  def destroy
    @community.channels.find_by!(slug: params[:id]).destroy
    redirect_to community_path(@community), notice: "Channel removed. Its posts are now in General."
  end

  def require_owner!
    redirect_to community_path(@community), alert: "Only the community owner can change channels." unless @community.owned_by?(current_user)
  end

  private

  def set_community_and_require_membership!
    @community = Community.find_by!(slug: params[:community_slug])
    redirect_to communities_path, alert: "That community is private." unless @community.member?(current_user)
  end
end
