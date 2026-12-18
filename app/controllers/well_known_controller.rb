# frozen_string_literal: true

# Files phones fetch from /.well-known to trust that brethreign.com links may
# open in the Brethreign app instead of the browser.
class WellKnownController < ApplicationController
  ANDROID_PACKAGE = "com.brethreign.app"

  # SHA-256 fingerprints of the keys the Android app is signed with:
  # Google Play's app signing key (Play installs) and our upload key (direct installs).
  ANDROID_CERT_FINGERPRINTS = [
    "DB:02:1B:A8:7B:D4:5E:44:42:E7:B7:DF:AD:47:D3:66:69:5D:DB:37:6F:F0:90:29:46:5A:D5:DB:8B:3C:82:6A",
    "CC:2D:4E:52:81:38:0B:78:BF:29:4D:3C:B0:69:84:C6:70:E3:B9:1F:52:A5:61:37:B8:D1:CC:0C:35:4E:6E:CD"
  ].freeze

  # Paths that open in the app (same list as the Android app's App Links).
  # Everything people share: breaths and short links, profiles and cards,
  # rooms, communities and their invites, series and toons, Pages, games,
  # live events and the seasonal pages. Sign-in, OAuth, password, email
  # one-off links, outreach start/opt-out, giving and admin stay on the web.
  APP_PATHS = %w[
    /posts /b/ /u/ /in/ /join/ /people /my-connections /brethren_cards
    /rooms /circles /communities /c/ /series /p/ /pages
    /feed /notifications /inbox /bookmarks /search /invite
    /scripture /reading_plans /resources /bible-today /blog /history
    /games /answered /live/ /advent /grateful /pathways /picks/ /around /future /reels
  ].freeze

  # The home page itself (shared as brethreign.com/?ref=…). Exact match only.
  APP_EXACT_PATHS = %w[/].freeze

  IOS_BUNDLE_ID = "com.brethreign.app"

  # iPhone: Apple fetches this to trust brethreign.com links for the app. The
  # app ID is our Apple Team ID + bundle ID; with no Team ID set there's no file.
  def apple_app_site_association
    team_id = ENV["APPLE_TEAM_ID"].presence || ENV["APNS_TEAM_ID"].presence
    return head :not_found unless team_id

    expires_in 1.hour, public: true
    components = APP_EXACT_PATHS.map { |path| { "/" => path } } +
                 APP_PATHS.map { |path| { "/" => "#{path}*" } }
    render json: {
      applinks: { details: [ { appIDs: [ "#{team_id}.#{IOS_BUNDLE_ID}" ], components: components } ] }
    }
  end

  def assetlinks
    expires_in 1.hour, public: true
    render json: [
      {
        relation: [ "delegate_permission/common.handle_all_urls" ],
        target: {
          namespace: "android_app",
          package_name: ANDROID_PACKAGE,
          sha256_cert_fingerprints: ANDROID_CERT_FINGERPRINTS
        }
      }
    ]
  end
end
