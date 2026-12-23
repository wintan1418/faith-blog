# frozen_string_literal: true

# Keeps scrapers from hammering Brethreign. Most crawler traffic (Nov 2026:
# ~50,000 one-page visits a month to Bible verse pages) pretends to be Chrome
# and ignores robots.txt, so the main shield is at Cloudflare; these rules
# catch what reaches the app.
#
# Counters live in memory, per server process: cheap (no database writes on
# every request) and good enough for "this IP is clearly a bot".
class Rack::Attack
  # Off in tests (every test request comes from one IP); its own test switches it on.
  self.enabled = !Rails.env.test?
  Rack::Attack.cache.store = ActiveSupport::Cache::MemoryStore.new(size: 32.megabytes)

  # Training and SEO crawlers we don't want reading the site. Search engines
  # that send people to us (Google, Bing, DuckDuckGo, ChatGPT search) are not listed.
  SCRAPERS = %w[
    bytespider ccbot amazonbot petalbot ahrefsbot semrushbot mj12bot dotbot dataforseobot blexbot
    barkrowler imagesiftbot diffbot meta-externalagent meta-externalfetcher timpibot omgili gptbot
    claudebot anthropic-ai claude-web cohere-ai ai2bot youbot scrapy img2dataset
  ].freeze
  SCRAPER_UA = Regexp.union(SCRAPERS.map { |name| /#{Regexp.escape(name)}/i })

  # Paths that are cheap or must never be limited (health checks, assets, live updates).
  QUIET_PATHS = %r{\A/(?:up|assets|cable|rails/active_storage|service-worker|manifest|favicon|icon|apple-touch)}

  def self.real_ip(req) = req.get_header("HTTP_CF_CONNECTING_IP").presence || req.ip

  blocklist("scraper user agents") do |req|
    SCRAPER_UA.match?(req.user_agent.to_s)
  end

  # Bible verse pages are what crawlers walk, one after another. A person
  # reading turns a page every few seconds at most.
  throttle("scripture pages per ip", limit: 40, period: 1.minute) do |req|
    real_ip(req) if req.get? && req.path.start_with?("/scripture")
  end

  # Everything else: generous, because many Nigerian phone users share one
  # carrier IP and the app makes a few requests per screen.
  throttle("all pages per ip", limit: 1500, period: 5.minutes) do |req|
    real_ip(req) unless QUIET_PATHS.match?(req.path)
  end

  # Posting API: counted per token (a digest, never the token itself), so one
  # busy CRM can't flood the feed. 30 posts an hour, at most 5 in a minute.
  def self.api_token_key(req)
    header = req.get_header("HTTP_AUTHORIZATION").to_s
    token = header.start_with?("Bearer ") ? header.delete_prefix("Bearer ").strip : req.get_header("HTTP_X_BRETHREIGN_TOKEN").to_s
    token.present? ? OpenSSL::Digest::SHA256.hexdigest(token) : "ip:#{real_ip(req)}"
  end

  def self.api_post?(req) = req.post? && req.path.start_with?("/api/v1/posts")

  throttle("api posts per token per hour", limit: 30, period: 1.hour) do |req|
    api_token_key(req) if api_post?(req)
  end

  throttle("api posts per token per minute", limit: 5, period: 1.minute) do |req|
    api_token_key(req) if api_post?(req)
  end

  # Reading and managing posts: their own limits, so the posting limits above
  # stay as they are.
  def self.api_read?(req) = req.get? && req.path.start_with?("/api/v1/posts")
  def self.api_change?(req) = (req.patch? || req.put? || req.delete?) && req.path.start_with?("/api/v1/posts")

  throttle("api reads per token", limit: 120, period: 5.minutes) do |req|
    api_token_key(req) if api_read?(req)
  end

  throttle("api edits and deletes per token per hour", limit: 60, period: 1.hour) do |req|
    api_token_key(req) if api_change?(req)
  end

  # Anything else on the API (token checks), per IP.
  throttle("api calls per ip", limit: 120, period: 5.minutes) do |req|
    real_ip(req) if req.path.start_with?("/api/")
  end

  self.blocklisted_responder = lambda do |_req|
    [ 403, { "content-type" => "text/plain" }, [ "Automated access is not allowed.\n" ] ]
  end

  self.throttled_responder = lambda do |req|
    retry_after = (req.env["rack.attack.match_data"] || {})[:period].to_i
    if req.path.start_with?("/api/")
      body = { error: "Too many requests. Try again in a little while.", code: "too_many_requests", retry_after: retry_after }.to_json
      next [ 429, { "content-type" => "application/json", "retry-after" => retry_after.to_s }, [ body ] ]
    end
    [ 429, { "content-type" => "text/plain", "retry-after" => retry_after.to_s }, [ "Too many requests. Please slow down.\n" ] ]
  end
end

ActiveSupport::Notifications.subscribe(/rack_attack/) do |_name, _start, _finish, _id, payload|
  req = payload[:request]
  next unless %i[blocklist throttle].include?(req.env["rack.attack.match_type"])

  Rails.logger.info("[rack-attack] #{req.env['rack.attack.match_type']} #{req.env['rack.attack.matched']} " \
                    "ip=#{Rack::Attack.real_ip(req)} path=#{req.path} ua=#{req.user_agent.to_s[0, 80]}")
end
