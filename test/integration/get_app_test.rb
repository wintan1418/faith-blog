# frozen_string_literal: true

require "test_helper"

# The website always shows "Get the app" (not inside the apps), and the invite
# page helps members spread the word with the launch flyers and their link.
class GetAppTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    @me = create_member("app_sharer", welcomed_at: Time.current, tour_completed_at: Time.current)
    # Nothing else asking for attention: email verified, and the hello card closed.
    @me.mark_email_verified!
    @me.dismiss_card!(FeedController::FIRST_BREATH_CARD_KEY)
    @me.dismiss_card!("future-tour-2026") # the strip shows once the tour notice is closed
  end

  test "the feed shows Get the app on the website, not in the apps" do
    sign_in @me
    get feed_path
    assert_select "[data-testid=get-app-card] a[href=?]", AppDownloadsController::PLAY
    assert_select "[data-testid=get-app-strip] a[href=?]", AppDownloadsController::APP_STORE
    get feed_path, headers: { "User-Agent" => "Brethreign/1.0.14; Hotwire Native Android; Turbo Native Android" }
    assert_select "[data-testid^=get-app-]", count: 0
  end

  test "the invite page has the flyers and a share message with the member's own link" do
    sign_in @me
    get invite_friends_path
    assert_response :success
    assert_select "[data-testid=share-the-app] img[src='/share/android/brethreign-on-google-play-story.png']"
    wa = css_select("[data-testid=share-the-app] a.is-wa").first["href"]
    assert_includes CGI.unescape(wa), "/join/#{@me.username}", "the message carries the member's own invite link"
    %w[story portrait square landscape].each { |f| assert File.exist?(Rails.root.join("public/share/android/brethreign-on-google-play-#{f}.png")) }
  end

  test "the home page offers the app a few seconds in, with both stores" do
    get root_path
    assert_select "[data-testid=app-prompt][hidden][data-app-prompt-delay-value='4000']" do
      assert_select "a[data-testid=app-prompt-android][href=?]", AppDownloadsController::PLAY
      assert_select "a[data-testid=app-prompt-ios][href=?]", AppDownloadsController::APP_STORE
    end
    assert_select "[data-testid=app-prompt][data-guest-gate-allow]", 1, "closing it must not open the sign-up wall"
    assert_select "[data-testid=app-prompt][data-app-prompt-track-url-value=?]", landing_track_path
  end

  test "what visitors do with the home page app prompt is counted" do
    %w[app_shown app_store app_dismiss].each do |event|
      assert_difference -> { Ahoy::Event.where(name: "Landing: #{event}").count } do
        post landing_track_path, params: { event: event, label: "ios" },
                                 headers: { "User-Agent" => "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 Safari/604.1" }
      end
      assert_response :no_content
    end
  end

  test "the feed's app prompt isn't counted as landing traffic" do
    sign_in @me
    get feed_path
    assert_select "[data-testid=app-prompt][data-app-prompt-track-url-value]", 0
  end

  test "members who have only used the website are offered the app on the feed" do
    sign_in @me
    get feed_path
    assert_select "[data-testid=app-prompt][data-app-prompt-key-value=member]", 1

    UserDevice.create!(user: @me, device_digest: "d1", name: "Brethreign app on Android", platform: "android_app")
    get feed_path
    assert_select "[data-testid=app-prompt]", 0, "they already have the app"
  end

  test "the prompt never shows inside the apps" do
    sign_in @me
    get feed_path, headers: { "User-Agent" => "Brethreign/1.0.14; Hotwire Native Android; Turbo Native Android" }
    assert_select "[data-testid=app-prompt]", 0
  end
end
