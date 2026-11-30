# frozen_string_literal: true

require "test_helper"

# Crawlers walked our Bible verse pages tens of thousands of times a day
# (Nov 2026). Named scrapers are refused; anyone flipping pages faster than a
# person reads is slowed down; people and search engines are not affected.
class BotDefenseTest < ActionDispatch::IntegrationTest
  CHROME = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/153.0.0.0 Safari/537.36"

  setup do
    Rack::Attack.enabled = true
    Rack::Attack.reset!
  end

  teardown do
    Rack::Attack.reset!
    Rack::Attack.enabled = false
  end

  test "named AI and SEO scrapers are refused" do
    get root_path, headers: { "User-Agent" => "Mozilla/5.0 (compatible; Bytespider; spider-feedback@bytedance.com)" }
    assert_response :forbidden
    get root_path, headers: { "User-Agent" => "Mozilla/5.0 (compatible; AhrefsBot/7.0; +http://ahrefs.com/robot/)" }
    assert_response :forbidden
  end

  test "search engines and the app are let in" do
    get root_path, headers: { "User-Agent" => "Mozilla/5.0 (compatible; Googlebot/2.1; +http://www.google.com/bot.html)" }
    assert_response :success
    get root_path, headers: { "User-Agent" => "Brethreign/1.0.14; Hotwire Native Android; Turbo Native Android" }
    assert_response :success
  end

  test "flipping through scripture pages faster than a person reads is slowed down" do
    travel_to Time.zone.at(1_800_000_010) # early in a one-minute window, so all 41 land in it
    statuses = 41.times.map do
      get "/scripture/john-3-16", headers: { "User-Agent" => CHROME, "CF-Connecting-IP" => "203.0.113.9" }
      response.status
    end
    assert_not_includes statuses.first(40), 429
    assert_equal 429, statuses.last
    assert response.headers["retry-after"].to_i.positive?

    get "/scripture/john-3-16", headers: { "User-Agent" => CHROME, "CF-Connecting-IP" => "198.51.100.7" }
    assert_not_equal 429, response.status, "another visitor is unaffected"
  end

  test "robots.txt asks AI training crawlers to stay away and keeps search engines" do
    robots = Rails.public_path.join("robots.txt").read
    assert_match(/User-agent: ClaudeBot/, robots)
    assert_match(/User-agent: Bytespider/, robots)
    assert_no_match(/User-agent: Googlebot/, robots)
  end
end
