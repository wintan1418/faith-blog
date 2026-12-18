# frozen_string_literal: true

# /reels: short vertical videos, full screen, one after another. Anyone can
# watch (guests too, so a shared link opens straight into the reel); liking
# needs an account. Posting is in preview, for admins only (Reel.can_post?).
class ReelsController < ApplicationController
  FEED_SIZE = 30

  before_action :authenticate_user!, only: %i[new create destroy like]
  before_action :require_poster, only: %i[new create]
  before_action :set_reel, only: %i[show destroy like view]

  member_rate_limit to: 10, within: 1.hour, only: :create, name: "reel-create"
  member_rate_limit to: 120, within: 1.minute, only: :like, name: "reel-like", json: true

  def index
    @reels = feed
    load_likes
  end

  # A shared link: the feed, starting with this reel.
  def show
    return redirect_to(reels_path, alert: "That reel isn't available.") unless @reel.published?

    @reels = [ @reel ] + feed.where.not(id: @reel.id).first(FEED_SIZE - 1)
    load_likes
    render :index
  end

  def new
    @reel = Reel.new
    @mine = current_user.reels.where(removed_at: nil).order(created_at: :desc).limit(12)
  end

  def create
    @reel = current_user.reels.build(caption: params.dig(:reel, :caption))
    @reel.source.attach(params.dig(:reel, :source)) if params.dig(:reel, :source).present?

    if @reel.save
      redirect_to new_reel_path, notice: "Got it. Your reel is being prepared and goes live in a minute or two."
    else
      @mine = current_user.reels.where(removed_at: nil).order(created_at: :desc).limit(12)
      render :new, status: :unprocessable_entity
    end
  end

  def destroy
    return head(:forbidden) unless @reel.owned_by?(current_user) || current_user_admin?

    @reel.remove!
    redirect_to new_reel_path, notice: "Reel removed."
  end

  def like
    like = @reel.reel_likes.find_by(user: current_user)
    like ? like.destroy! : @reel.reel_likes.create!(user: current_user)
    render json: { liked: like.nil?, likes: @reel.reload.likes_count }
  rescue ActiveRecord::RecordNotUnique
    render json: { liked: true, likes: @reel.reload.likes_count }
  end

  # Counted once per reel per browser session, after a couple of seconds of watching.
  def view
    seen = Array(session[:seen_reels]).last(200)
    unless seen.include?(@reel.id)
      Reel.where(id: @reel.id).update_all("views_count = views_count + 1")
      session[:seen_reels] = seen + [ @reel.id ]
    end
    head :no_content
  end

  private

  def feed
    Reel.published.includes(user: { profile: { avatar_attachment: :blob } }, poster_attachment: :blob)
        .order(created_at: :desc).limit(FEED_SIZE)
  end

  def load_likes
    @liked_ids = user_signed_in? ? current_user.reel_likes.where(reel_id: @reels.map(&:id)).pluck(:reel_id).to_set : Set.new
  end

  def set_reel
    @reel = Reel.find(params[:id])
  end

  def require_poster
    redirect_to reels_path, alert: "Posting reels is in preview for now. Watch this space." unless Reel.can_post?(current_user)
  end
end
