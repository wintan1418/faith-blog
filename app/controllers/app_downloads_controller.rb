# frozen_string_literal: true

# brethreign.com/download (and /app): one link for every flyer and QR code.
# Android phones go to Google Play, iPhones and iPads to the App Store, and
# computers get a small page with both. Each visit is counted by platform.
class AppDownloadsController < ApplicationController
  PLAY = "https://play.google.com/store/apps/details?id=com.brethreign.app"
  APP_STORE = "https://apps.apple.com/app/id6835821959"

  def show
    platform = detect_platform
    ahoy.track("App download", platform: platform, ref: params[:ref].to_s.first(40).presence)
    case platform
    when "android" then redirect_to PLAY, allow_other_host: true
    when "ios" then redirect_to APP_STORE, allow_other_host: true
    end
  end

  private

  def detect_platform
    ua = request.user_agent.to_s
    return "android" if ua.match?(/Android/i)
    return "ios" if ua.match?(/iPhone|iPad|iPod/i)
    "web"
  end
end
