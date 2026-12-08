# frozen_string_literal: true

# Add or remove someone from your Close friends list (Status settings).
class CloseFriendsController < ApplicationController
  before_action :authenticate_user!
  member_rate_limit to: 120, within: 1.minute, only: %i[create destroy], name: "close-friends"

  def create
    friend = User.active.find(params[:user_id])
    friendship = current_user.close_friendships.find_or_initialize_by(friend: friend)
    saved = friendship.persisted? || friendship.save
    respond(saved ? nil : friendship.errors.full_messages.to_sentence)
  end

  def destroy
    current_user.close_friendships.where(friend_id: params[:user_id]).delete_all
    respond(nil)
  end

  private

  def respond(error)
    respond_to do |format|
      format.json { render json: { ok: error.nil?, error: error }, status: error ? :unprocessable_entity : :ok }
      format.html { redirect_back fallback_location: status_settings_path, **(error ? { alert: error } : {}) }
    end
  end
end
