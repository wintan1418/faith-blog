# frozen_string_literal: true

class CommunityAsksController < ApplicationController
  before_action :authenticate_user!
  before_action :set_community_and_require_membership!

  before_action :require_workspace!

  def create
    ask = @community.asks.build(user: current_user, kind: nested_param(:community_ask, :kind).to_s.presence_in(%w[ask offer]) || "ask",
                                title: nested_param(:community_ask, :title).to_s.strip, details: nested_param(:community_ask, :details).to_s.strip.presence)
    if ask.save
      redirect_to community_path(@community, tab: "asks"), notice: "Posted to the board."
    else
      redirect_to community_path(@community, tab: "asks"), alert: ask.errors.full_messages.to_sentence
    end
  end

  # The author marks it sorted (or reopens it).
  def close
    ask = @community.asks.find(params[:id])
    return redirect_to(community_path(@community, tab: "asks"), alert: "Only the person who posted it can close it.") unless ask.user_id == current_user.id

    ask.update!(closed_at: ask.closed? ? nil : Time.current)
    redirect_to community_path(@community, tab: "asks"), notice: (ask.closed? ? "Marked as sorted." : "Reopened.")
  end

  def destroy
    ask = @community.asks.find(params[:id])
    unless ask.user_id == current_user.id || @community.owned_by?(current_user)
      return redirect_to community_path(@community, tab: "asks"), alert: "You can only remove your own."
    end

    ask.destroy
    redirect_to community_path(@community, tab: "asks"), notice: "Removed."
  end

  def require_workspace!
    redirect_to community_path(@community) unless @community.workspace?
  end

  private

  def set_community_and_require_membership!
    @community = Community.find_by!(slug: params[:community_slug])
    redirect_to communities_path, alert: "That community is private." unless @community.member?(current_user)
  end
end
