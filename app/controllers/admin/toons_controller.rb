# frozen_string_literal: true

# Admin → Toons studio: write a Brethreign Toons episode (strip, intro,
# question, verses), publish it now or schedule it, and see what's coming up.
# For admins and the team member given the "toons" area. Episodes post as
# the BrethreignToons account (ToonEpisode), so nobody shares its password.
class Admin::ToonsController < ApplicationController
  before_action :authenticate_user!
  before_action -> { authenticate_staff_area!(:toons) }
  before_action :require_toons_account
  layout "admin"

  def index
    scope = Post.where(user: ToonEpisode.account).where.not(series_id: nil).includes(:series)
    @upcoming = scope.scheduled.order(:scheduled_for)
    @recent = scope.published.order(published_at: :desc).limit(20)
  end

  def new
    @episode = ToonEpisode.new(publish_at: ToonEpisode.next_slot.strftime("%Y-%m-%dT%H:%M"))
    @episode.series_id = params[:series_id] if params[:series_id]
    @episode.episode = ToonEpisode.next_episodes[@episode.series_id] if @episode.series_id
  end

  def create
    @episode = ToonEpisode.new(episode_params.except(:strip))
    @episode.strip = episode_params[:strip]
    if (post = @episode.save)
      ModerationLog.log_action(moderator: current_user, action: post.scheduled? ? "toon_scheduled" : "toon_published", target: post, notes: post.title)
      when_text = post.scheduled? ? "scheduled for #{l(post.scheduled_for.in_time_zone(ToonEpisode::ZONE), format: :long)} (Lagos)" : "published"
      redirect_to admin_toons_path, notice: "#{post.title} is #{when_text}."
    else
      render :new, status: :unprocessable_entity
    end
  end

  # Cancel an episode that hasn't gone out yet.
  def destroy
    post = Post.scheduled.find_by!(id: params[:id], user: ToonEpisode.account)
    ModerationLog.log_action(moderator: current_user, action: "toon_cancelled", target: post, notes: post.title)
    post.destroy!
    redirect_to admin_toons_path, notice: "#{post.title} was cancelled."
  end

  private

  def episode_params
    params.expect(toon_episode: %i[series_id episode title intro question references returns publish_at strip])
  end

  def require_toons_account
    return if ToonEpisode.account && ToonEpisode.room

    redirect_to admin_moderation_reviews_path, alert: "The BrethreignToons account or the Toons room is missing."
  end
end
