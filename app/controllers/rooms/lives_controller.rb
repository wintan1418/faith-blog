# frozen_string_literal: true

# A Room's hosts (its moderators) and staff take the Room live for a while,
# or end it early.
class Rooms::LivesController < ApplicationController
  before_action :authenticate_user!
  before_action :set_room
  before_action :require_host

  def create
    minutes = RoomLiveSession::LENGTHS.include?(params[:minutes].to_i) ? params[:minutes].to_i : 60
    session = @room.live_sessions.new(started_by: current_user, title: params[:title].presence || "Live in #{@room.name}",
                                      link: params[:link], ends_at: minutes.minutes.from_now)
    if session.save
      session.joined_by!(current_user)
      redirect_to @room, notice: "#{@room.name} is live for #{minutes} minutes.", status: :see_other
    else
      redirect_to @room, alert: session.errors.full_messages.to_sentence, status: :see_other
    end
  end

  def destroy
    @room.live_session&.end!
    redirect_to @room, notice: "The live session has ended.", status: :see_other
  end

  private

  def set_room
    @room = Room.friendly.find(params[:room_id])
    raise ActiveRecord::RecordNotFound unless @room.accessible_by?(current_user)
  end

  def require_host
    redirect_to(@room, alert: "Only this Room's hosts can go live.", status: :see_other) unless @room.host?(current_user)
  end
end
