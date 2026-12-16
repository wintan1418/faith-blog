# frozen_string_literal: true

# brethreign.com/download (and /app): one link for every flyer and QR code.
# Android phones go to Google Play, iPhones and iPads to the App Store, and
# computers get a small page with both; inside the apps it says "you're
# already here" with a review link. Each visit is counted by platform.
# A store badge on our own pages links here with ?to=android|ios&ref=<place>,
# so every tap is counted by where it came from before the store opens, and
# Google Play gets the place as its install referrer (Play Console then
# shows installs by utm_source).
class AppDownloadsController < ApplicationController
  PLAY = "https://play.google.com/store/apps/details?id=com.brethreign.app"
  APP_STORE = "https://apps.apple.com/app/id6835821959"

  def show
    platform = params[:to].presence_in(%w[android ios]) || detect_platform
    ahoy.track("App download", platform: platform, ref: params[:ref].to_s.first(40).presence, in_app: hotwire_native_app?)
    # Inside the app, a redirect to a store can't load in the app's web view
    # (it shows an error). They already have the app: say so, and offer a
    # store link (opened outside the app) to leave a review, and sharing.
    return render(:in_app) if hotwire_native_app?

    case platform
    when "android" then redirect_to play_url, allow_other_host: true
    when "ios" then redirect_to APP_STORE, allow_other_host: true
    end
  end

  private

  def play_url
    ref = params[:ref].to_s.gsub(/[^a-z0-9-]/i, "").first(40)
    ref.present? ? "#{PLAY}&referrer=#{CGI.escape("utm_source=#{ref}&utm_medium=web")}" : PLAY
  end

  def detect_platform
    ua = request.user_agent.to_s
    return "android" if ua.match?(/Android/i)
    return "ios" if ua.match?(/iPhone|iPad|iPod/i)
    "web"
  end
end
