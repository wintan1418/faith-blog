# frozen_string_literal: true

module Settings
  class NotificationsController < ApplicationController
    before_action :authenticate_user!

    def edit
      @room_memberships = current_user.room_memberships.includes(:room).order("rooms.name")
      @bible_habit = BibleHabit.for(current_user)
    end

    def update
      enabled_ids = Array(params[:room_membership_ids]).map(&:to_i)
      # An unticked box sends nothing; that means "off" (nil crashed the NOT NULL column).
      current_user.update(email_notifications_enabled: ActiveModel::Type::Boolean.new.cast(params[:email_notifications_enabled]) == true)

      if params.key?(:email_messages_enabled)
        current_user.update(email_messages_enabled: ActiveModel::Type::Boolean.new.cast(params[:email_messages_enabled]) == true)
      end
      update_quiet_hours if params.key?(:quiet_hours)
      update_feedback_surveys if params.key?(:feedback_surveys)
      toggle_card(WinBack::OPT_OUT_KEY, params[:we_missed_you]) if params.key?(:we_missed_you)
      toggle_card(PeopleNearYou::OPT_OUT_KEY, params[:people_near_you]) if params.key?(:people_near_you)
      if params.key?(:show_in_nearby) && current_user.profile && !current_user.profile.minor?
        current_user.profile.update(show_in_nearby: params[:show_in_nearby] == "1")
      end
      toggle_card(ProfileViews::OPT_OUT_KEY, params[:profile_view_alerts]) if params.key?(:profile_view_alerts)
      current_user.profile&.update(browse_privately: params[:browse_privately] == "1") if params.key?(:browse_privately)
      toggle_card(FridayNightLive::OPT_OUT_KEY, params[:friday_night_live]) if params.key?(:friday_night_live)
      toggle_card(Christmas2026::OPT_OUT_KEY, params[:christmas_countdown]) if params.key?(:christmas_countdown)
      toggle_card(Together::OPT_OUT_KEY, params[:together_alerts]) if params.key?(:together_alerts)
      toggle_card(ConversationsNudge::OPT_OUT_KEY, params[:weekly_conversations]) if params.key?(:weekly_conversations)
      current_user.update(welcome_team: params[:welcome_team] == "1") if params.key?(:welcome_team)

      current_user.room_memberships.find_each do |membership|
        membership.update(notifications_enabled: enabled_ids.include?(membership.id))
      end

      redirect_to edit_settings_notifications_path, notice: "Notification settings updated."
    end

    private

    # On = the opt-out key removed; off = remembered on the account.
    def toggle_card(key, value)
      if value == "1"
        current_user.update_column(:dismissed_cards, current_user.dismissed_cards - [ key ])
      else
        current_user.dismiss_card!(key)
      end
    end

    # Quiet hours: on or off, and the window in whole local hours.
    def update_quiet_hours
      choice = optional_params(:quiet_hours)
      changes = { quiet_hours_enabled: ActiveModel::Type::Boolean.new.cast(choice[:enabled]) == true }
      { start: :quiet_hours_start, end: :quiet_hours_end }.each do |key, column|
        hour = Integer(choice[key].to_s, exception: false)
        changes[column] = hour if QuietHours::HOURS.cover?(hour)
      end
      # Checked above; update_columns so unrelated account validations never block it.
      current_user.update_columns(changes)
    end

    # Surveys off = a remembered key on the account (FeedbackCampaign::OPT_OUT_KEY).
    def update_feedback_surveys
      key = FeedbackCampaign::OPT_OUT_KEY
      if params[:feedback_surveys] == "1"
        current_user.update_column(:dismissed_cards, current_user.dismissed_cards - [ key ])
      else
        current_user.dismiss_card!(key)
      end
    end
  end
end
