# frozen_string_literal: true

# Adds or takes back an emoji reaction on a community post or reply. Members
# only. Answers with the refreshed reaction bar, so the page does not reload.
class CommunityReactionsController < ApplicationController
  before_action :authenticate_user!

  def toggle
    @community = Community.find_by!(slug: params[:community_slug])
    return redirect_to(communities_path, alert: "That community is private.") unless @community.member?(current_user)

    breath = @community.breaths.find(params[:on] == "reply" ? params[:breath_id] : params[:id])
    @target = params[:on] == "reply" ? breath.replies.find(params[:id]) : breath
    CommunityReaction.toggle!(@target, current_user, params[:emoji].to_s)
    respond_to do |format|
      format.turbo_stream do
        render turbo_stream: turbo_stream.replace(helpers.dom_id(@target, :reactions),
                                                  partial: "communities/reactions", locals: { community: @community, target: @target.reload })
      end
      format.html { redirect_to community_path(@community, anchor: "cw-post-#{breath.id}") }
    end
  rescue ActiveRecord::RecordInvalid
    head :unprocessable_entity
  end
end
