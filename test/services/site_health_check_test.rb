# frozen_string_literal: true

require "test_helper"
require "minitest/mock"

class SiteHealthCheckTest < ActiveSupport::TestCase
  setup do
    ENV["AI_MODERATION_STUB"] = "1"
    room = Room.create!(name: "Health Room", description: "x", room_type: :general, is_public: true)
    author = create_member("health_author", tour_completed_at: Time.current)
    Post.create!(user: author, room: room, title: "A breath", content: "Peace", status: :published, moderation_status: :approved)
  end

  test "signs in as the hidden monitor and finds every main page working" do
    alerts = []
    ErrorAlert.stub(:notify, ->(**kw) { alerts << kw }) do
      failures = SiteHealthCheck.call
      assert_empty failures, failures.map { |f| "#{f.path}: #{f.problem}" }.join(", ")
    end
    assert_empty alerts
    monitor = User.find_by(email: SiteHealthCheck::EMAIL)
    assert monitor.site_monitor?
    assert_not_includes User.active, monitor, "the monitor never shows in member lists"
    assert_equal 0, Announcement.where(user: monitor).count, "no 'new member' announcement"
  end

  test "a broken page raises an alert naming it" do
    alerts = []
    GamesController.class_eval do
      alias_method :__index_ok, :index
      define_method(:index) { raise "boom" }
    end
    ErrorAlert.stub(:notify, ->(**kw) { alerts << kw }) do
      failures = SiteHealthCheck.call
      assert_equal [ "/games" ], failures.map(&:path)
    end
    assert_match "Games", alerts.first[:title]
  ensure
    GamesController.class_eval { alias_method :index, :__index_ok } if GamesController.method_defined?(:__index_ok)
  end

  test "with a web server to ask, it checks over HTTP like a signed-in browser" do
    seen = []
    app = lambda do |env|
      req = Rack::Request.new(env)
      seen << { path: req.path, method: req.request_method, host: env["HTTP_HOST"], proto: env["HTTP_X_FORWARDED_PROTO"], cookie: env["HTTP_COOKIE"], email: req.params.dig("user", "email") }
      case [ req.request_method, req.path ]
      when [ "POST", "/users/sign_in" ] then [ 303, { "location" => "/feed", "set-cookie" => "_session=abc; path=/; HttpOnly" }, [] ]
      when [ "GET", "/games" ] then [ 500, {}, [ "boom" ] ]
      else [ 200, { "content-type" => "text/html" }, [ %(<input name="authenticity_token" value="tok">) ] ]
      end
    end
    server = Puma::Server.new(app, nil, min_threads: 1, max_threads: 2)
    port = server.add_tcp_listener("127.0.0.1", 0).addr[1]
    server.run

    browser = SiteHealthCheck::LocalBrowser.new("http://127.0.0.1:#{port}", host: "brethreign.com")
    assert_equal 200, browser.get("/users/sign_in")
    assert_match "authenticity_token", browser.response.body
    assert_equal 303, browser.post("/users/sign_in", params: { authenticity_token: "tok", user: { email: "m@example.com", password: "x" } })
    assert_equal "/feed", browser.response.location
    assert_equal 500, browser.get("/games")

    assert_equal "m@example.com", seen[1][:email], "nested form fields arrive as user[email]"
    assert_equal "_session=abc", seen[2][:cookie], "the sign-in cookie is sent on later pages"
    assert(seen.all? { |r| r[:host] == "brethreign.com" && r[:proto] == "https" })
  ensure
    server&.stop(true)
  end

  test "it asks the web server only when it knows where one is" do
    assert_kind_of ActionDispatch::Integration::Session, SiteHealthCheck.browser
    ENV["HEALTH_CHECK_ORIGIN"] = "http://127.0.0.1:9"
    assert_kind_of SiteHealthCheck::LocalBrowser, SiteHealthCheck.browser
  ensure
    ENV.delete("HEALTH_CHECK_ORIGIN")
  end

  test "it takes the sign-in form's token, not the Google button's above it" do
    page = <<~HTML
      <form action="/users/auth/google_oauth2" method="post"><input type="hidden" name="authenticity_token" value="google"></form>
      <form class="auth" action="/users/sign_in" method="post"><input type="hidden" name="authenticity_token" value="signin"></form>
    HTML
    assert_equal "signin", SiteHealthCheck.sign_in_token(page)
    assert_equal "page-wide", SiteHealthCheck.sign_in_token(%(<meta name="csrf-token" content="page-wide">) + page)
  end

  # 21 Dec 2026: the after-deploy check and the 10-minute check overlapped. The
  # second run's fresh password signed the first run out halfway through its pages.
  test "a second run signing in signs the first run out, so runs must never overlap" do
    hc = SiteHealthCheck.new
    monitor = SiteHealthCheck.monitor_user
    first = SiteHealthCheck.browser
    assert hc.send(:sign_in, first, monitor)
    assert hc.send(:sign_in, SiteHealthCheck.browser, monitor.reload)
    first.get("/inbox")
    assert_includes first.response.location.to_s, "/users/sign_in", "this is why two runs at once report healthy pages as broken"

    assert_equal 1, SiteHealthCheckJob.concurrency_limit
    assert_equal "site_health_check", SiteHealthCheckJob.new.concurrency_key.split("/").last
  end
end
