# frozen_string_literal: true

require "test_helper"

# "/" for signed-out web visitors: the scroll-story home page. The earlier
# welcome page stays at /welcome-classic (welcome_page_test.rb covers it).
class HomePageTest < ActionDispatch::IntegrationTest
  APP_AGENT = "Brethreign/1.0.20; Hotwire Native Android; Turbo Native Android"

  test "the home page is the scroll story, open to search engines, with both stores" do
    get root_path
    assert_response :success
    assert_select "meta[name=robots][content*=noindex]", 0
    assert_select "meta[name=description][content*='Built on Christian values, open to everyone']"
    assert_select ".hp[data-guest-gate-allow]"
    assert_select "h1.hp-display", /Find room to/
    assert_select ".hp-chapter", 4
    assert_select "[data-testid=landing-communities][href=?]", for_communities_path
    assert_select ".hp-badges a[href=?]", app_download_path(to: "android", ref: "landing-final")
    assert_select ".hp-badges a[href=?]", app_download_path(to: "ios", ref: "landing-final")
    assert_select "a.hp-btn[href=?]", new_user_registration_path, minimum: 2
    assert_select ".lp", 0
    assert_no_match(/style="/, css_select(".hp-chapter, .hp-hero, .hp-final").to_s, "no inline styles")
  end

  test "Join and Look around taps are counted, and the app is offered a few seconds in" do
    get root_path
    assert_select ".hp[data-controller~='landing-join'][data-landing-join-track-url-value=?]", landing_track_path
    events = css_select(".hp [data-landing-join-event-param]").map { |el| el["data-landing-join-event-param"] }
    assert_includes events, "hero_join"
    assert_includes events, "hero_browse"
    assert_empty events - LandingTracksController::EVENTS, "only events the counter accepts"
    assert_select "[data-testid=app-prompt][data-app-prompt-key-value=home]", 1
  end

  test "the footer has Give, the ways in, the social links and who built it" do
    get root_path
    assert_select "footer.hp-foot" do
      assert_select "a.hp-foot-give[href=?]", donation_path
      assert_select "a[href=?]", future_path
      assert_select "a[href=?]", privacy_path
      assert_select "a.sx-link", minimum: 3
      assert_select "button[data-testid=built-by][data-action='build-credit#open']", "Oluwadare Technology Ltd"
      assert_select "dialog.ocr-card" do
        assert_select ".ocr-title", "Oluwadare Technology Ltd"
        assert_select ".ocr-facts dd", "Juwon Oluwadare"
        assert_select "a[href='https://oluwintan.com']", minimum: 1
      end
      assert_select ".sx-follow.is-brand a.sx-link.is-x"
    end
    assert_select ".hp-top a.hp-give[href=?]", donation_path
    assert_select "[data-testid=landing-future] a[href=?]", future_path
  end

  test "the nations members are in turn as a ring of flags, with no member count" do
    %w[NG GH US].each_with_index do |code, i|
      Ahoy::Visit.create!(visit_token: "nation-#{i}", visitor_token: "nation-#{i}", user_id: create_member("hp_nation_#{i}").id, country: code, started_at: Time.current)
    end
    Rails.cache.delete(LandingNumbers::CACHE_KEY)
    get root_path
    assert_select "[data-testid=landing-nations].has-3 .hp-orbit-flag", 3
    assert_includes response.body, LandingNumbers.flag("GH")
    assert_no_match(/The family so far/, response.body)
  end

  test "every way in sits in the hero: Join, the app store for this phone, and a QR code for computers" do
    get root_path, headers: { "User-Agent" => "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) Safari/604.1" }
    assert_select "[data-testid=landing-hero-ways-in] a.hp-btn[href=?]", new_user_registration_path
    assert_select ".hp-badges-hero a[data-testid=get-app-ios][href=?]", app_download_path(to: "ios", ref: "landing-hero")
    assert_select ".hp-badges-hero a[data-testid=get-app-play]", 0, "an iPhone sees only its own store"
    assert_select "[data-testid=landing-qr] svg"
    events = css_select(".hp [data-landing-join-event-param]").map { |el| el["data-landing-join-event-param"] }
    assert_includes events, "hero_google"
    assert_includes events, "hero_app"
  end

  test "Continue with Google is in the hero when Google sign-in is set up" do
    saved = ENV.values_at("GOOGLE_CLIENT_ID", "GOOGLE_CLIENT_SECRET")
    ENV["GOOGLE_CLIENT_ID"] = "id"
    ENV["GOOGLE_CLIENT_SECRET"] = "secret"
    get root_path
    assert_select "[data-testid=landing-hero-ways-in] .hp-google .google-auth-button", text: /Continue with Google/
  ensure
    ENV["GOOGLE_CLIENT_ID"], ENV["GOOGLE_CLIENT_SECRET"] = saved
  end

  test "every chapter shows a real screenshot that exists" do
    get root_path
    sources = css_select(".hp-phone img").map { |img| img["src"] }
    assert_equal 5, sources.size
    sources.each { |src| assert Rails.root.join("public", src.delete_prefix("/")).exist?, "#{src} is missing" }
  end

  test "the page makes no promise about ads, and keeps the positioning line" do
    get root_path
    assert_no_match(/no ads/i, response.body)
    assert_match "Built on Christian values, open to everyone", response.body
  end

  test "the earlier page is kept at its own address, out of search engines" do
    get classic_home_path
    assert_response :success
    assert_select ".lp"
    assert_select "meta[name=robots][content*=noindex]"

    get classic_home_path, headers: { "User-Agent" => APP_AGENT }
    assert_redirected_to root_path
  end

  test "the old preview address goes to the home page, and the apps still open the feed" do
    get "/home-preview"
    assert_redirected_to "/"

    get root_path, headers: { "User-Agent" => APP_AGENT }
    assert_select ".hp", 0
  end
end
