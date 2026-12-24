# frozen_string_literal: true

# "Suggest a Room": members propose a Room, others vote it up, and staff
# open the ones people want (which creates the Room) or set them aside.
class RoomIdeasController < ApplicationController
  before_action :authenticate_user!
  before_action :set_idea, except: :create
  before_action :require_staff, only: %i[open decline]

  def create
    idea = current_user.room_ideas.new(params.expect(room_idea: %i[name description]))
    if idea.save
      idea.votes.create!(user: current_user) # your own idea starts with your vote
      redirect_to rooms_path(anchor: "room-ideas"), notice: "Thanks. Your idea is up for votes."
    else
      redirect_to rooms_path(anchor: "room-ideas"), alert: idea.errors.full_messages.to_sentence
    end
  end

  def vote
    @idea.votes.find_or_create_by!(user: current_user) if @idea.open?
    respond_with_idea
  rescue ActiveRecord::RecordNotUnique
    respond_with_idea
  end

  def unvote
    @idea.votes.find_by(user: current_user)&.destroy
    respond_with_idea
  end

  def open
    room = @idea.open_room!(by: current_user)
    redirect_to room, notice: "#{room.name} is open.", status: :see_other
  rescue ActiveRecord::RecordInvalid => e
    redirect_to rooms_path(anchor: "room-ideas"), alert: e.record.errors.full_messages.to_sentence, status: :see_other
  end

  def decline
    @idea.decline!(by: current_user)
    redirect_to rooms_path(anchor: "room-ideas"), notice: "Idea set aside.", status: :see_other
  end

  private

  def set_idea
    @idea = RoomIdea.find(params[:id])
  end

  def require_staff
    redirect_to(rooms_path, alert: "Only the Brethreign team can open Rooms.") unless current_user.admin_or_moderator?
  end

  def respond_with_idea
    @idea.reload
    respond_to do |format|
      format.turbo_stream { render turbo_stream: turbo_stream.replace(@idea, partial: "rooms/idea", locals: { idea: @idea, top: RoomIdea.open.maximum(:votes_count) }) }
      format.html { redirect_to rooms_path(anchor: "room-ideas"), status: :see_other }
    end
  end
end
