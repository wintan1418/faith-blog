# frozen_string_literal: true

# Replies in the thread under a community post. Members only.
class CommunityRepliesController < ApplicationController
  before_action :authenticate_user!
  before_action :set_community_and_require_membership!
  before_action :set_breath

  def create
    reply = @breath.replies.build(user: current_user, body: nested_param(:community_reply, :body).to_s)
    if reply.save
      redirect_to community_path(@community, channel: params[:channel].presence, anchor: "cw-post-#{@breath.id}"), notice: "Reply sent."
    else
      redirect_to community_path(@community, anchor: "cw-post-#{@breath.id}"), alert: reply.errors.full_messages.to_sentence
    end
  end

  def destroy
    reply = @breath.replies.find(params[:id])
    unless reply.user_id == current_user.id || @community.owned_by?(current_user)
      return redirect_to community_path(@community), alert: "You can only remove your own replies."
    end

    reply.destroy
    redirect_to community_path(@community, anchor: "cw-post-#{@breath.id}"), notice: "Reply removed."
  end

  private

  def set_community_and_require_membership!
    @community = Community.find_by!(slug: params[:community_slug])
    redirect_to communities_path, alert: "That community is private." unless @community.member?(current_user)
  end

  def set_breath
    @breath = @community.breaths.find(params[:breath_id])
  end
end
