# frozen_string_literal: true

# Opens a chat with a greeting already typed, from a birthday or work
# anniversary alert (Notification::Greeting). When a chat isn't possible
# (not connected, blocked, or the account is gone) it falls back to their
# profile, or the alerts page.
class GreetingsController < ApplicationController
  before_action :authenticate_user!

  def show
    notification = current_user.notifications.find(params[:id])
    notification.update_column(:read_at, Time.current) if notification.read_at.nil?
    person = notification.actor
    draft = Notification::Greeting.for(notification)
    return redirect_to(person ? user_path(person.username) : notifications_path) unless draft && can_message?(person)

    conversation = Conversation.find_or_create_between!(current_user, person)
    redirect_to conversation_path(conversation, draft: draft)
  end

  private

  def can_message?(person)
    current_user.connected_with?(person) && !MessageBlock.between?(current_user, person)
  end
end
