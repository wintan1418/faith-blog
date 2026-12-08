# frozen_string_literal: true

require "test_helper"

# Android checks this file before letting brethreign.com links open in the app.
class WellKnownTest < ActionDispatch::IntegrationTest
  test "assetlinks.json names the Android app and its signing keys" do
    get "/.well-known/assetlinks.json"

    assert_response :success
    assert_equal "application/json", response.media_type
    target = response.parsed_body.first["target"]
    assert_equal "com.brethreign.app", target["package_name"]
    assert_equal 2, target["sha256_cert_fingerprints"].size
  end

  test "apple-app-site-association names the iPhone app once a Team ID is set" do
    get "/.well-known/apple-app-site-association"
    assert_response :not_found

    with_env("APPLE_TEAM_ID" => "ABCDE12345") do
      get "/.well-known/apple-app-site-association"
      assert_response :success
      assert_equal "application/json", response.media_type
      details = response.parsed_body.dig("applinks", "details").first
      assert_equal [ "ABCDE12345.com.brethreign.app" ], details["appIDs"]
      assert_includes details["components"], { "/" => "/posts*" }
    end
  end

  test "shared links open in the app: invites, short links, series, Pages, games and the home page" do
    with_env("APPLE_TEAM_ID" => "ABCDE12345") do
      get "/.well-known/apple-app-site-association"
      components = response.parsed_body.dig("applinks", "details").first["components"]
      %w[/c/* /communities* /b/* /series* /p/* /games* /live/* /advent* /grateful* /in/* /join/*].each do |pattern|
        assert_includes components, { "/" => pattern }
      end
      assert_includes components, { "/" => "/" }, "the home page (brethreign.com/?ref=…) opens the app"
    end
  end

  test "sign-in, password, outreach, giving and admin links stay in the browser" do
    with_env("APPLE_TEAM_ID" => "ABCDE12345") do
      get "/.well-known/apple-app-site-association"
      patterns = response.parsed_body.dig("applinks", "details").first["components"].map { |c| c["/"] }
      %w[/users/sign_in /users/password/edit /start/abc /outreach/opt-out/abc /give /donation /admin /verify-email].each do |path|
        refute patterns.any? { |pattern| File.fnmatch(pattern, path) }, "#{path} must not open the app"
      end
    end
  end

  test "every app path is a real route" do
    samples = { "/b/" => "/b/abc", "/c/" => "/c/abc", "/u/" => "/u/someone", "/in/" => "/in/someone",
                "/join/" => "/join/someone", "/p/" => "/p/someone", "/live/" => "/live/x", "/picks/" => "/picks/1" }
    # /circles is a redirect to /communities, kept so old circle invites still open the app.
    (WellKnownController::APP_PATHS + WellKnownController::APP_EXACT_PATHS - %w[/circles]).each do |prefix|
      path = samples.fetch(prefix, prefix)
      recognized = Rails.application.routes.recognize_path(path, method: :get) rescue nil
      recognized ||= begin
        Rails.application.routes.recognize_path("#{path.chomp('/')}/1", method: :get)
      rescue ActionController::RoutingError
        nil
      end
      assert recognized, "#{prefix} isn't a route"
    end
  end

  private

  def with_env(vars)
    saved = vars.keys.to_h { |k| [ k, ENV[k] ] }
    vars.each { |k, v| ENV[k] = v }
    yield
  ensure
    saved.each { |k, v| ENV[k] = v }
  end
end
