# frozen_string_literal: true

class CommunityPrayersController < ApplicationController
  before_action :authenticate_user!
  before_action :set_community_and_require_membership!
  before_action :set_prayer, only: [ :destroy, :amen, :answered ]

  def create
    prayer = @community.prayers.build(prayer_params.merge(user: current_user))
    if prayer.save
      redirect_to community_path(@community, tab: "prayers"), notice: "Added to the prayer list. The community has been told."
    else
      redirect_to community_path(@community, tab: "prayers"), alert: prayer.errors.full_messages.to_sentence
    end
  end

  def destroy
    unless @prayer.user_id == current_user.id || @community.owned_by?(current_user)
      return redirect_to community_path(@community, tab: "prayers"), alert: "You can only remove prayers you added."
    end

    @prayer.destroy
    redirect_to community_path(@community, tab: "prayers"), notice: "Prayer removed from the list."
  end

  # Toggle "I prayed" on a list entry.
  def amen
    existing = @prayer.amens.find_by(user: current_user)
    if existing
      existing.destroy
    else
      @prayer.amens.find_or_create_once_by!(user: current_user)
    end
    redirect_to community_path(@community, tab: "prayers")
  end

  def answered
    unless @prayer.user_id == current_user.id || @community.owned_by?(current_user)
      return redirect_to community_path(@community, tab: "prayers"), alert: "Only the one who asked (or the owner) can mark it answered."
    end

    @prayer.mark_answered!(by: current_user)
    redirect_to community_path(@community, tab: "prayers"), notice: "Marked answered. The community rejoices with you."
  end

  private

  def set_community_and_require_membership!
    @community = Community.find_by!(slug: params[:community_slug])
    redirect_to communities_path, alert: "That community is private." unless @community.member?(current_user)
  end

  def set_prayer
    @prayer = @community.prayers.find(params[:id])
  end

  def prayer_params
    params.expect(community_prayer: [ :title, :details ])
  end
end
