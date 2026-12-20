# frozen_string_literal: true

# "Write a trailer" in a breath's share menu: show returns the member's last
# trailer for this breath (no try spent); create writes a new one with
# Ai::Share::TrailerWriter. FREE_TRIES per breath per member, unlimited for
# super admins.
class ShareTrailersController < ApplicationController
  before_action :authenticate_user!
  before_action :set_post
  member_rate_limit to: 20, within: 10.minutes, only: :create, name: "share-trailer", json: true

  def show
    render json: payload(ShareTrailer.latest(current_user, @post))
  end

  def create
    left = ShareTrailer.tries_left(current_user, @post)
    return render(json: payload(ShareTrailer.latest(current_user, @post)).merge(error: "You've used both tries for this breath. Your last trailer is still here to share."), status: :unprocessable_entity) if left&.zero?

    result = Ai::Share::TrailerWriter.call(@post)
    trailer = ShareTrailer.create!(post: @post, user: current_user, body: result[:body], model: result[:model])
    render json: payload(trailer)
  rescue Ai::Share::TrailerWriter::Error => e
    Rails.logger.warn("[share-trailer] post #{@post.id}: #{e.message}")
    render json: payload(ShareTrailer.latest(current_user, @post)).merge(error: "Couldn't write a trailer just now. Please try again."), status: :service_unavailable
  end

  private

  def set_post
    @post = Post.friendly.find(params[:id])
    head(:not_found) unless @post.visible_to?(current_user)
  rescue ActiveRecord::RecordNotFound
    head :not_found
  end

  def payload(trailer)
    url = post_url(@post, ref: ShareReferral.ref_for(current_user, @post))
    { trailer: trailer&.body, text: trailer&.share_text(url), url: url,
      closing: ShareTrailer::CLOSING, tries_left: ShareTrailer.tries_left(current_user, @post) }
  end
end
