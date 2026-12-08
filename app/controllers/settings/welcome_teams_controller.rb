# frozen_string_literal: true

module Settings
  # Join or leave the welcome team: told when someone posts for the first
  # time, to say hello (FirstBreathWelcomeJob). From the feed card or settings.
  class WelcomeTeamsController < ApplicationController
    before_action :authenticate_user!

    def update
      joining = params[:welcome_team] == "1"
      current_user.update!(welcome_team: joining)
      current_user.dismiss_card!(FeedController::WELCOME_TEAM_CARD_KEY) if joining
      notice = joining ? "You're on the welcome team. We'll let you know when someone posts for the first time." : "You've left the welcome team."
      redirect_back fallback_location: edit_settings_notifications_path, notice: notice
    end
  end
end
