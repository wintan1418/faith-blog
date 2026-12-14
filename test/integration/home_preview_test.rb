# frozen_string_literal: true

require "test_helper"

# /home-preview: the scroll-story version of the welcome page, kept beside the
# live one for comparison.
class HomePreviewTest < ActionDispatch::IntegrationTest
  APP_AGENT = "Brethreign/1.0.20; Hotwire Native Android; Turbo Native Android"

  test "it opens signed out, tells search engines to stay away, and offers both stores" do
    get home_preview_path
    assert_response :success
    assert_select "meta[name=robots][content*=noindex]"
    assert_select ".hp[data-controller='home-preview'][data-guest-gate-allow]"
    assert_select "h1.hp-display", /Find room to/
    assert_select ".hp-chapter", 5
    assert_select ".hp-badges a[href=?]", AppDownloadsController::PLAY
    assert_select ".hp-badges a[href=?]", AppDownloadsController::APP_STORE
    assert_select "a.hp-btn[href=?]", new_user_registration_path, minimum: 2
    assert_select "[data-testid=app-prompt]", 0, "the app prompt stays off this page"
    assert_no_match(/style="/, css_select(".hp").to_s, "no inline styles")
  end

  test "every chapter shows a real screenshot that exists" do
    get home_preview_path
    sources = css_select(".hp-phone img").map { |img| img["src"] }
    assert_equal 6, sources.size
    sources.each { |src| assert Rails.root.join("public", src.delete_prefix("/")).exist?, "#{src} is missing" }
  end

  test "the live welcome page is still the welcome page" do
    get root_path
    assert_select ".lp"
    assert_select ".hp", 0
    assert_no_match "home-preview", response.body, "the preview isn't linked from the home page"
  end

  test "inside the apps it goes to the feed's front door instead" do
    get home_preview_path, headers: { "User-Agent" => APP_AGENT }
    assert_redirected_to root_path
  end
end
