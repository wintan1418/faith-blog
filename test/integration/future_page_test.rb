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
    coming = doc.css(".ft-ch-title, .ft-ch-num, .ft-more h3, #ladder .ft-rung:not(.is-live) b").map(&:text).join(" | ")
    LIVE_FEATURES.each do |feature|
      refute_includes coming, feature, "#{feature} is live, so it belongs in 'Already here', not the coming sections"
    end
    %w[Reels Podcasts Events Mentorship].each { |future| assert_match(/#{future}/i, coming) }
  end

  test "the tour is about features, not dates: no timeline, months or years" do
    get future_path
    doc = Nokogiri::HTML(response.body)
    assert_empty doc.css("#road, .ft-road, .ft-when"), "the timeline was removed"
    features = doc.css("#ladder, [data-testid=future-features], [data-testid=future-coming]").map(&:text).join(" ")
    months = %w[January February March April May June July August September October November December Jan Feb Mar Apr Jun Jul Aug Sep Sept Oct Nov Dec]
    months.each { |m| refute_match(/\b#{m}\b/i, features, "#{m} should not appear in the feature sections") }
    refute_match(/\b20\d\d\b/, features, "no years in the feature sections")
    refute_match(/\b(Now|Next|Later)\b ·/, features)
  end

  test "multilingual is a headline chapter, with non-Latin scripts" do
    get future_path
    assert_select "[data-testid=future-languages] h2", text: /your language/i
    assert_select "[data-testid=future-languages] .ft-greet[lang=ar]", text: "مرحبا"
    assert_select "[data-testid=future-languages] .ft-greet[lang=zh]", text: "你好"
    assert_select "[data-testid=future-languages] .ft-greet[lang=yo]"
    assert_select "[data-testid=future-languages] [data-translate-text]", text: "Grateful for this community."
    assert_select ".ft-prog a[href='#languages']"
    # It comes first among the feature chapters.
    assert_equal "languages", Nokogiri::HTML(response.body).css("[data-chapter]").first["data-chapter"]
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
