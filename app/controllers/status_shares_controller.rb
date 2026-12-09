# frozen_string_literal: true

# "Share to my Status" from a breath's share menu: a short caption and an
# audience, then the breath goes on your status as a card (StatusShare).
class StatusSharesController < ApplicationController
  before_action :authenticate_user!
  before_action :set_shareable

  member_rate_limit to: 10, within: 1.minute, only: :create, name: "status-share"

  def new
    @status = current_user.statuses.build(kind: :shared, shareable: @shareable, audience: :followers)
    @communities = current_user.communities.order(:name)
    @refusal = StatusShare.refusal(current_user, @shareable)
  end

  def create
    community = current_user.communities.find_by(id: params.dig(:status, :community_id)) if params.dig(:status, :audience) == "community"
    @status = StatusShare.create!(user: current_user, shareable: @shareable, caption: params.dig(:status, :body),
                                  audience: params.dig(:status, :audience).presence || "followers", community: community)
    redirect_to status_viewer_path(current_user.username, status: @status.id), notice: "It's on your status for 24 hours."
  rescue StatusShare::NotShareable => e
    redirect_to new_status_share_path(type: params[:type], id: params[:id]), alert: e.message
  rescue ActiveRecord::RecordInvalid => e
    @status = e.record
    @communities = current_user.communities.order(:name)
    @refusal = nil
    render :new, status: :unprocessable_entity
  end

  private

  def set_shareable
    @shareable = StatusShare.find_shareable(params[:type], params[:id])
  rescue ActiveRecord::RecordNotFound
    redirect_to feed_path, alert: "That isn't available any more."
  end
end
