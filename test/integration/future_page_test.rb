# frozen_string_literal: true

require "test_helper"

# Brethreign Tomorrow (/future): public, honest about what's live, and ends
# with Give.
class FuturePageTest < ActionDispatch::IntegrationTest
  include Warden::Test::Helpers

  # Already live on Brethreign: these must never appear in the "coming" sections.
  LIVE_FEATURES = [ "Communities", "Word Hunt", "Brethreign Toons", "Friday Night Live", "Breathers around you",
                    "Seeds", "iPhone", "Android", "Church & organisation pages", "Games" ].freeze

  teardown { Warden.test_reset! }

  test "guests can take the tour, and it ends with Give and Share" do
    get future_path
    assert_response :success
    assert_select "h1", text: /Brethreign\s+Tomorrow/
    assert_select "title", text: /Brethreign Tomorrow/
    assert_select "meta[property='og:image'][content$='/future-img/og-future.jpg']"
    assert_select "a[data-testid=future-give][href^='/donation']"
    assert_select "button[data-action='future#share']", text: /Share this tour/
    assert_select "#already a[href='#{communities_path}']"
    assert_select "#already a[href='#{word_hunt_path}']"
  end

  test "members see it too" do
    login_as create_member("future_member"), scope: :user
    get future_path
    assert_response :success
    assert_select "[data-testid=future-page]"
  end

  test "the coming sections never present live features as future" do
    get future_path
    doc = Nokogiri::HTML(response.body)
    # Feature names only (descriptions may mention Seeds or rooms in passing).
    coming = doc.css(".ft-spot h3, .ft-more h3, #road .ft-milestone li, #ladder .ft-rung:not(.ft-s-live) b").map(&:text).join(" | ")
    LIVE_FEATURES.each do |feature|
      refute_includes coming, feature, "#{feature} is live, so it belongs in 'Already here', not the coming sections"
    end
    %w[Reels Podcasts Events Mentorship].each { |future| assert_includes coming, future }
  end

  test "/roadmap redirects to the tour" do
    get "/roadmap"
    assert_redirected_to "/future"
  end

  test "the tour is linked from the landing page, the sitemap and app links" do
    get root_path
    assert_select "[data-testid=landing-future] a[href='#{future_path}']"
    get "/sitemaps/pages.xml"
    assert_includes response.body, "/future"
    assert_includes WellKnownController::APP_PATHS, "/future"
  end
end
