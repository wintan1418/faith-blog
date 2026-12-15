# frozen_string_literal: true

class CommunityBreathsController < ApplicationController
  before_action :authenticate_user!
  before_action :set_community_and_require_membership!

  def create
    channel = @community.channels.find_by(slug: nested_param(:community_breath, :channel).to_s)
    breath = @community.breaths.build(user: current_user, body: nested_param(:community_breath, :body).to_s, channel: channel)
    pictures = Array(nested_param(:community_breath, :images)).select { |file| file.respond_to?(:content_type) }
    breath.images.attach(pictures) if pictures.any?
    if breath.save
      redirect_to community_path(@community, channel: channel&.slug), notice: "Posted."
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

  def pin
    set_pin(Time.current, "Pinned to the top.")
  end

  def unpin
    set_pin(nil, "Unpinned.")
  end

  private

  def set_pin(at, notice)
    return redirect_to(community_path(@community), alert: "Only the community owner can pin posts.") unless @community.owned_by?(current_user)

    @community.breaths.find(params[:id]).update!(pinned_at: at)
    redirect_to community_path(@community), notice: notice
  end


  def set_community_and_require_membership!
    @community = Community.find_by!(slug: params[:community_slug])
    redirect_to communities_path, alert: "That community is private." unless @community.member?(current_user)
  end
end
