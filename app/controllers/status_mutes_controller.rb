# frozen_string_literal: true

# "Mute their status" from the viewer, and unmute from Status settings.
class StatusMutesController < ApplicationController
  before_action :authenticate_user!

  def create
    muted = User.active.where.not(id: current_user.id).find(params[:user_id])
    current_user.status_mutes.find_or_create_by!(muted: muted)
    respond_to do |format|
      format.json { render json: { ok: true } }
      format.html { redirect_back fallback_location: status_settings_path, notice: "You won't see #{muted.display_name}'s status." }
    end
  rescue ActiveRecord::RecordNotUnique
    head :ok
  end

  def destroy
    current_user.status_mutes.where(muted_id: params[:user_id]).delete_all
    respond_to do |format|
      format.json { render json: { ok: true } }
      format.html { redirect_back fallback_location: status_settings_path, notice: "Unmuted." }
    end
  end
end
