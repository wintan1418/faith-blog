# frozen_string_literal: true

class CommunityCheckinsController < ApplicationController
  before_action :authenticate_user!
  before_action :set_community_and_require_membership!

  before_action :require_workspace!

  # Set (or reword) this week's goal.
  def create
    checkin = @community.checkins.find_or_initialize_by(user: current_user, week_on: CommunityCheckin.this_week)
    checkin.goal = nested_param(:community_checkin, :goal).to_s.strip
    if checkin.save
      redirect_to community_path(@community, tab: "week"), notice: "Your goal for this week is set."
    else
      redirect_to community_path(@community, tab: "week"), alert: checkin.errors.full_messages.to_sentence
    end
  end

  # Report back on your own goal: done or not, with a line on how it went.
  def update
    checkin = @community.checkins.find_by!(id: params[:id], user: current_user)
    status = nested_param(:community_checkin, :status).to_s.presence_in(%w[done missed open]) || "done"
    if checkin.update(status: status, outcome: nested_param(:community_checkin, :outcome).to_s.strip.presence)
      redirect_to community_path(@community, tab: "week"), notice: (status == "done" ? "Well done. Marked as done." : "Saved.")
    else
      redirect_to community_path(@community, tab: "week"), alert: checkin.errors.full_messages.to_sentence
    end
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
