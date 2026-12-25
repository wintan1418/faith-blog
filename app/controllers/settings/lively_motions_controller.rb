# frozen_string_literal: true

module Settings
  # On/off for "Lively motion": the springy, splitting glass bar. Calm is the
  # default so nothing wobbles for anyone who finds motion hard on the eyes.
  # Saved on the account, so it follows the member to every device.
  class LivelyMotionsController < ApplicationController
    before_action :authenticate_user!

    def update
      on = ActiveModel::Type::Boolean.new.cast(params[:on]) == true
      current_user.update!(lively_motion: on)
      redirect_back fallback_location: edit_settings_accent_path,
                    notice: on ? "Lively motion is on." : "Calm motion is on."
    end
  end
end
