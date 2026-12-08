# frozen_string_literal: true

class CommunityPrayersController < ApplicationController
  before_action :authenticate_user!
  before_action :set_community_and_require_membership!
  before_action :set_prayer, only: [ :destroy, :amen, :answered ]

  def create
    prayer = @community.prayers.build(prayer_params.merge(user: current_user))
    if prayer.save
      redirect_to community_path(@community, tab: "prayers"), notice: @community.vocab[:added_notice]
    else
      redirect_to community_path(@community, tab: "prayers"), alert: prayer.errors.full_messages.to_sentence
    end
  end

  def destroy
    unless @prayer.user_id == current_user.id || @community.owned_by?(current_user)
      return redirect_to community_path(@community, tab: "prayers"), alert: @community.vocab[:remove_denied]
    end

    @prayer.destroy
    redirect_to community_path(@community, tab: "prayers"), notice: @community.vocab[:removed_notice]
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
      return redirect_to community_path(@community, tab: "prayers"), alert: @community.vocab[:done_denied]
    end

    @prayer.mark_answered!(by: current_user)
    redirect_to community_path(@community, tab: "prayers"), notice: @community.vocab[:done_notice]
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
