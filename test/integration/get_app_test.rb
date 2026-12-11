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
end
