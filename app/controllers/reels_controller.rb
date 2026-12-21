# frozen_string_literal: true

# /reels: short vertical videos, full screen, one after another. Anyone can
# watch (guests too, so a shared link opens straight into the reel); liking
# needs an account. Posting is in preview, for admins only (Reel.can_post?).
class ReelsController < ApplicationController
  FEED_SIZE = 30

  SEND_MAX = 10 # people per send
  GUEST_PREVIEW = 3 # reels a visitor watches before being asked to join

  before_action :authenticate_user!, only: %i[new create destroy like save recipients send_to]
  before_action :require_poster, only: %i[new create]
  before_action :set_reel, only: %i[show destroy like save view recipients send_to]
  before_action :require_published, only: %i[recipients send_to]

  member_rate_limit to: 10, within: 1.hour, only: :create, name: "reel-create"
  member_rate_limit to: 120, within: 1.minute, only: :like, name: "reel-like", json: true
  member_rate_limit to: 120, within: 1.minute, only: :save, name: "reel-save", json: true
  member_rate_limit to: 20, within: 1.hour, only: :send_to, name: "reel-send"

  # Grouped by person: each person's reels together (newest first), people in
  # order of their latest reel. ?by=username shows one person's reels only;
  # ?from=username starts with them, then everyone else (the feed row's covers).
  def index
    @by = person(params[:by])
    @tab = params[:tab] == "following" && user_signed_in? && !@by ? "following" : "for_you"
    reels = @by ? feed.where(user: @by) : feed
    reels = reels.where(user_id: current_user.following_ids) if @tab == "following"
    first = @by || person(params[:from])
    @reels = by_person(reels, first_user_id: first&.id)
    limit_for_guests
    load_likes
  end

  # A shared link: the feed, starting with this reel.
  def show
    return redirect_to(reels_path, alert: "That reel isn't available.") unless @reel.published?

    list = by_person([ @reel ] + feed.where.not(id: @reel.id).first(FEED_SIZE - 1), first_user_id: @reel.user_id)
    @reels = [ @reel ] + (list - [ @reel ]) # the shared reel first, then the rest of that person's
    limit_for_guests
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

  # The bookmark on the rail: save to watch again, tap again to unsave.
  def save
    saved = @reel.reel_saves.find_by(user: current_user)
    saved ? saved.destroy! : @reel.reel_saves.create!(user: current_user)
    render json: { saved: saved.nil? }
  rescue ActiveRecord::RecordNotUnique
    render json: { saved: true }
  end

  def like
    like = @reel.reel_likes.find_by(user: current_user)
    like ? like.destroy! : @reel.reel_likes.create!(user: current_user)
    render json: { liked: like.nil?, likes: @reel.reload.likes_count }
  rescue ActiveRecord::RecordNotUnique
    render json: { liked: true, likes: @reel.reload.likes_count }
  end

  # "Send to people": pick connections (the only people you can message).
  def recipients
    @people = current_user.connections.select(&:active?).sort_by { |u| u.display_name.downcase }
  end

  # Each picked connection gets the reel in your chat with them, with an optional note.
  def send_to
    ids = Array(params[:user_ids]).map(&:to_i).uniq.first(SEND_MAX)
    people = User.where(id: ids & current_user.connection_ids).active.to_a
    return redirect_to(recipients_reel_path(@reel), alert: "Pick at least one person.") if people.empty?

    note = params[:note].to_s.strip.first(500)
    sent = people.count do |person|
      next false if MessageBlock.between?(current_user, person)

      conversation = Conversation.find_or_create_between!(current_user, person)
      conversation.messages.create(sender: current_user, reel: @reel, body: note).persisted?
    end
    redirect_to reel_path(@reel), notice: sent.positive? ? "Sent to #{helpers.pluralize(sent, "person")}." : "It couldn't be sent."
  end

  # Counted once per reel per browser session, after a couple of seconds of watching.
  # Counted once per browser session. Replies with the count, and whether
  # this view was new, so the player can show the new number.
  def view
    seen = Array(session[:seen_reels]).last(200)
    counted = !seen.include?(@reel.id)
    if counted
      Reel.where(id: @reel.id).update_all("views_count = views_count + 1")
      session[:seen_reels] = seen + [ @reel.id ]
    end
    render json: { counted: counted, views: @reel.reload.views_count }
  end

  private

  def feed
    Reel.published.includes(user: { profile: { avatar_attachment: :blob } }, poster_attachment: :blob)
        .order(created_at: :desc).limit(FEED_SIZE)
  end

  # Usernames match whatever the case ("Wintan" or "wintan").
  def person(username)
    User.find_by("LOWER(username) = ?", username.to_s.downcase) if username.present?
  end

  # Each person's reels back to back, people ordered by their newest reel
  # (the list arrives newest first), optionally starting with one person.
  def by_person(reels, first_user_id: nil)
    groups = reels.to_a.group_by(&:user_id)
    order = groups.keys
    order.unshift(order.delete(first_user_id)) if first_user_id && order.include?(first_user_id)
    order.flat_map { |id| groups[id] }
  end

  # What this viewer has liked and saved, and who they follow, for the rail.
  def load_likes
    ids = @reels.map(&:id)
    @liked_ids = user_signed_in? ? current_user.reel_likes.where(reel_id: ids).pluck(:reel_id).to_set : Set.new
    @saved_ids = user_signed_in? ? current_user.reel_saves.where(reel_id: ids).pluck(:reel_id).to_set : Set.new
    @followed_ids = user_signed_in? ? current_user.following_ids.to_set : Set.new
  end

  def set_reel
    @reel = Reel.find(params[:id])
  end

  # Visitors who aren't signed in (someone opening a shared link) watch a few
  # reels, then a card asks them to join or get the app to keep watching.
  def limit_for_guests
    return if user_signed_in?

    @guest_gate = @reels.size > GUEST_PREVIEW
    @reels = @reels.first(GUEST_PREVIEW)
  end

  def require_published
    redirect_to reels_path, alert: "That reel isn't available." unless @reel.published?
  end

  def require_poster
    redirect_to reels_path, alert: "Posting reels is in preview for now. Watch this space." unless Reel.can_post?(current_user)
  end
end
