# frozen_string_literal: true

require "test_helper"

# brethreign.com/download: Android to Google Play, iPhone to the App Store,
# computers get a page with both.
class AppDownloadTest < ActionDispatch::IntegrationTest
  test "Android phones go to Google Play" do
    get app_download_path(ref: "flyer"), headers: { "User-Agent" => "Mozilla/5.0 (Linux; Android 14; Pixel 8) Chrome/120 Mobile" }
    assert_redirected_to "#{AppDownloadsController::PLAY}&referrer=utm_source%3Dflyer%26utm_medium%3Dweb"
  end

  test "a store badge on our pages picks the store and is counted by place" do
    computer = { "User-Agent" => "Mozilla/5.0 (Macintosh; Intel Mac OS X 14_0) Chrome/120" }
    assert_difference -> { Ahoy::Event.where(name: "App download").count }, 2 do
      get app_download_path(to: "ios", ref: "landing-hero"), headers: computer
      assert_redirected_to AppDownloadsController::APP_STORE
      get app_download_path(to: "android", ref: "landing-hero"), headers: computer
      assert_redirected_to "#{AppDownloadsController::PLAY}&referrer=utm_source%3Dlanding-hero%26utm_medium%3Dweb"
    end
    assert_equal "landing-hero", Ahoy::Event.where(name: "App download").last.properties["ref"]
  end

  test "an unknown store falls back to the device, and odd refs never reach the store link" do
    get app_download_path(to: "windows", ref: "<x>&y"), headers: { "User-Agent" => "Mozilla/5.0 (Linux; Android 14) Mobile" }
    assert_redirected_to "#{AppDownloadsController::PLAY}&referrer=utm_source%3Dxy%26utm_medium%3Dweb"
  end

  test "iPhones go to the App Store, /app too" do
    get "/app", headers: { "User-Agent" => "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) Safari/604.1" }
    assert_redirected_to AppDownloadsController::APP_STORE
  end

  test "computers get both buttons" do
    get app_download_path, headers: { "User-Agent" => "Mozilla/5.0 (Macintosh; Intel Mac OS X 14_0) Chrome/120" }
    assert_response :success
    assert_select "[data-testid=get-app-play][href=?]", AppDownloadsController::PLAY
    assert_select "[data-testid=get-app-ios][href=?]", AppDownloadsController::APP_STORE
  end

  test "inside the app it says you already have it, with a review link and sharing" do
    get app_download_path(ref: "announce"), headers: { "User-Agent" => "Brethreign/1.0.14; Hotwire Native Android; Turbo Native Android; Android 14" }
    assert_response :success
    assert_select "[data-testid=download-in-app]", text: /You have the Brethreign app/
    assert_select "[data-testid=download-rate][href=?]", AppDownloadsController::PLAY
    assert_select "[data-testid=download-share]"
  end
end
