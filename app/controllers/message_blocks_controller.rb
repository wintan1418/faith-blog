# frozen_string_literal: true

class MessageBlocksController < ApplicationController
  before_action :authenticate_user!
  before_action :set_user
  before_action :ensure_not_self
  before_action :ensure_blockable, only: :create

  def create
    current_user.message_blocks.find_or_create_once_by!(blocked: @user)
    redirect_back fallback_location: feed_path,
                  notice: "You blocked #{@user.display_name}. You won't see each other's breaths or messages, and they can't reach you."
  end

  def destroy
    current_user.message_blocks.find_by(blocked: @user)&.destroy
    redirect_back fallback_location: feed_path, notice: "You unblocked #{@user.display_name}."
  end

  private

  def set_user
    @user = User.find(params[:user_id])
  end

  def ensure_blockable
    redirect_back fallback_location: feed_path, alert: "#{@user.display_name} is a Brethreign admin and can't be blocked." if @user.super_admin?
  end

  def ensure_not_self
    redirect_to conversations_path, alert: "You cannot block yourself." if @user == current_user
  end
end
