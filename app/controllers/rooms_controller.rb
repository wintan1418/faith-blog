# frozen_string_literal: true

class RoomsController < ApplicationController
  before_action :authenticate_user!, except: [ :index, :show ]
  before_action :set_room, only: [ :show, :join, :leave ]

  def index
    @rooms = Room.public_rooms.ordered
    @ideas = RoomIdea.open.ranked.includes(:user).limit(8).to_a
    @my_idea_votes = current_user ? current_user.room_idea_votes.where(room_idea_id: @ideas.map(&:id)).pluck(:room_idea_id) : []
    @live_rooms = RoomLiveSession.by_room
  end

  def show
    @pagy, @posts = pagy(
      # Nobody blocked either way (anonymous breaths are never filtered by author).
      @room.posts.published.without_blocked_authors(current_user&.blocked_user_ids).for_cards.recent
    )
    @is_member = current_user&.room_memberships&.exists?(room: @room)
    @champions = @room.current_champions.to_a
    @champion_ids = @champions.map(&:user_id)
    @live = @room.live_session
    @live&.joined_by!(current_user)
    @live_rooms = RoomLiveSession.by_room
  end

  def join
    membership = current_user.room_memberships.find_or_initialize_by(room: @room)

    # Already a member (a double tap) counts as joined.
    if membership.persisted? || save_toggle(membership)
      redirect_to @room, notice: "You've joined #{@room.name}!"
    else
      redirect_to @room, alert: "Unable to join room."
    end
  end

  def leave
    membership = current_user.room_memberships.find_by(room: @room)

    if membership&.destroy
      redirect_to @room, notice: "You've left #{@room.name}."
    else
      redirect_to @room, alert: "Unable to leave room."
    end
  end

  private

  # A private room 404s for anyone who isn't a member or staff — including
  # "join", so it can't be entered by guessing its slug.
  def set_room
    @room = Room.friendly.find(params[:id])
    raise ActiveRecord::RecordNotFound unless @room.accessible_by?(current_user)
  end
end
