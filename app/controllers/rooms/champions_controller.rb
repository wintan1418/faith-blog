# frozen_string_literal: true

# A Room's hosts (its moderators) and staff pick this month's champions.
class Rooms::ChampionsController < ApplicationController
  before_action :authenticate_user!
  before_action :set_room
  before_action :require_host

  def create
    user = @room.members.find_by(id: params[:user_id]) || @room.members.find_by(username: params[:username].to_s.delete_prefix("@").strip)
    return redirect_to(@room, alert: "Pick someone who is a member of this Room.") unless user

    champion = @room.room_champions.new(user: user, chosen_by: current_user, note: params[:note].to_s.squish.presence)
    if champion.save
      Notification.create(user: user, actor: current_user, notifiable: champion, notification_type: :room_champion) unless user == current_user
      redirect_to @room, notice: "#{user.display_name} is a champion this month."
    else
      redirect_to @room, alert: champion.errors.full_messages.to_sentence
    end
  end

  def destroy
    @room.room_champions.current.find(params[:id]).destroy
    redirect_to @room, notice: "Champion removed.", status: :see_other
  end

  private

  def set_room
    @room = Room.friendly.find(params[:room_id])
    raise ActiveRecord::RecordNotFound unless @room.accessible_by?(current_user)
  end

  def require_host
    redirect_to(@room, alert: "Only this Room's hosts can choose champions.") unless RoomChampion.can_choose?(current_user, @room)
  end
end
