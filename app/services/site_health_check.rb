# frozen_string_literal: true

require "net/http"

# Opens the pages members use most, signed in as a hidden monitor account,
# exactly as a browser would. Any page that errors, or doesn't load, raises an
# ErrorAlert. Runs every 10 minutes and shortly after each deploy
# (SiteHealthCheckJob).
#
# In production the pages are asked of the running web server over HTTP
# (LocalBrowser). They used to be rendered inside the job worker, which loaded
# the whole website into that process and held about a gigabyte of memory for
# it. Without a web server to ask (tests, development) it renders in-process.
class SiteHealthCheck
  EMAIL = "site-monitor@brethreign.invalid".freeze
  USERNAME = "site_monitor".freeze

  Failure = Data.define(:name, :path, :problem)

  def self.call = new.call

  def call
    user = self.class.monitor_user
    session = self.class.browser
    return [ Failure.new("sign in", "/users/sign_in", "the monitor couldn't sign in") ] unless sign_in(session, user)

    failures = pages(user).filter_map do |name, path|
      status = session.get(path)
      problem = if status >= 500 then "returned #{status}"
      elsif status == 404 then "was not found (404), so the check list may be out of date"
      elsif status.between?(300, 399) && session.response.location.to_s.include?("/users/sign_in") then "signed the reader out"
      end
      Failure.new(name, path, problem) if problem
    rescue StandardError => e
      Failure.new(name, path, "#{e.class}: #{e.message.to_s.truncate(200)}")
    end

    report(failures)
    failures
  end

  # Fixed pages, plus a few real ones: the newest breath, room and author,
  # so content that breaks a page is caught too.
  def pages(user)
    list = {
      "Feed" => "/feed", "Following" => "/feed/following", "Trending" => "/feed/trending", "Updates" => "/feed/updates",
      "Inbox" => "/inbox", "New message" => "/inbox/new", "Notifications" => "/notifications",
      "Games" => "/games", "Rooms" => "/rooms", "Prayer circles" => "/circles", "New breath" => "/posts/new",
      "Own profile" => "/u/#{user.username}", "Settings" => "/settings/account/edit"
    }
    if (post = Post.published.where(moderation_status: :approved).order(published_at: :desc).first)
      list["Newest breath"] = "/posts/#{post.to_param}"
      list["Its author"] = "/u/#{post.user.username}" if post.user
    end
    if (room = Room.public_rooms.order(updated_at: :desc).first)
      list["Busiest room"] = "/rooms/#{room.to_param}"
    end
    list
  rescue StandardError
    list
  end

  HOST = -> { ENV["RAILS_HOST"].presence || "brethreign.com" }

  # The running web server when we know where it is, else the app in-process.
  def self.browser
    origin = ENV["HEALTH_CHECK_ORIGIN"].presence || (Rails.env.production? && ENV["PORT"].present? ? "http://127.0.0.1:#{ENV['PORT']}" : nil)
    return LocalBrowser.new(origin, host: HOST.call) if origin

    ActionDispatch::Integration::Session.new(Rails.application).tap do |session|
      session.host!(HOST.call)
      session.https!
    end
  end

  # Just enough of a browser to sign in and open pages on the local web server:
  # keeps cookies, says it came through the HTTPS proxy, and answers the same
  # way the in-process session does (get/post return the status).
  class LocalBrowser
    Response = Struct.new(:body, :location)
    attr_reader :response

    def initialize(origin, host:)
      @origin = URI(origin)
      @host = host
      @cookies = {}
    end

    def get(path) = request(Net::HTTP::Get.new(path))

    def post(path, params: {})
      request(Net::HTTP::Post.new(path).tap { |r| r.set_form_data(flatten(params)) })
    end

    private

    def request(req)
      req["Host"] = @host
      req["X-Forwarded-Proto"] = "https"
      req["X-Forwarded-Host"] = @host
      req["User-Agent"] = "BrethreignSiteMonitor/1.0"
      req["Accept"] = "text/html"
      req["Cookie"] = @cookies.map { |k, v| "#{k}=#{v}" }.join("; ") if @cookies.any?
      res = Net::HTTP.start(@origin.host, @origin.port, open_timeout: 5, read_timeout: 30) { |http| http.request(req) }
      Array(res.get_fields("set-cookie")).each do |line|
        name, value = line.split(";", 2).first.split("=", 2)
        @cookies[name.strip] = value.to_s
      end
      @response = Response.new(res.body.to_s, res["location"])
      res.code.to_i
    end

    # { user: { email: "a" } } → { "user[email]" => "a" }
    def flatten(params, prefix = nil)
      params.each_with_object({}) do |(key, value), out|
        name = prefix ? "#{prefix}[#{key}]" : key.to_s
        value.is_a?(Hash) ? out.merge!(flatten(value, name)) : out[name] = value.to_s
      end
    end
  end

  # The token the sign-in form needs. Not simply the first one on the page:
  # "Continue with Google" is a form of its own above the email form, and its
  # token is refused by the sign-in action ("Your session expired").
  def self.sign_in_token(html)
    html[/<meta name="csrf-token" content="([^"]+)"/, 1] ||
      html[%r{<form[^>]*action="/users/sign_in"[^>]*>.*?name="authenticity_token" value="([^"]+)"}m, 1]
  end

  def self.monitor_user
    user = User.find_by(email: EMAIL)
    return user if user
    password = SecureRandom.base58(32)
    User.create!(email: EMAIL, username: USERNAME, password: password, password_confirmation: password,
                 tour_completed_at: Time.current, welcomed_at: Time.current,
                 onboarding_dismissed_at: Time.current, background_rain: false)
  end

  private

  # Signs in through the real sign-in form, with a fresh password each run.
  def sign_in(session, user)
    password = SecureRandom.base58(32)
    user.update_columns(encrypted_password: Devise::Encryptor.digest(User, password))
    session.get("/users/sign_in")
    token = self.class.sign_in_token(session.response.body)
    session.post("/users/sign_in", params: { authenticity_token: token, user: { email: user.email, password: password } })
    session.get("/feed") == 200
  rescue StandardError => e
    Rails.logger.warn("[SiteHealthCheck] sign-in failed: #{e.class}: #{e.message}")
    false
  end

  def report(failures)
    return if failures.empty?
    lines = failures.map { |f| "• #{f.name} (#{f.path}): #{f.problem}" }
    ErrorAlert.notify(
      key: "health|#{failures.map(&:path).sort.join(',')}",
      title: failures.one? ? "Health check: #{failures.first.name} is broken" : "Health check: #{failures.size} pages are broken",
      detail: "The automatic check couldn't open these pages:\n#{lines.join("\n")}\nChecked at #{Time.current.utc.iso8601}"
    )
  end
end
