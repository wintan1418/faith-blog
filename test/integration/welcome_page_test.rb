# frozen_string_literal: true

require "test_helper"

# "/" for signed-out web visitors is a welcome page (brand, Join, Sign in);
# the public feed is one tap away, and the apps keep their old flow.
class WelcomePageTest < ActionDispatch::IntegrationTest
  APP_UA = "Brethreign/1.0.8; Hotwire Native Android; Turbo Native Android"

  # These cover the earlier welcome page, still served when HOME_PAGE=classic
  # (and at /welcome-classic). The scroll-story home page: home_page_test.rb.
  setup do
    @front_door = HomeController.front_door
    HomeController.front_door = :classic
    @member = create_member("welcome_member")
    room = Room.create!(name: "Welcome Room", description: "x", is_public: true)
    @post = Post.create!(title: "Morning grace", content: "Grace.", room: room, user: @member, status: "published")
  end

  teardown { HomeController.front_door = @front_door }

  test "signed-out web visitors get the welcome page, not the feed" do
    get root_path

    assert_response :success
    assert_select "h1#lp-title", text: "Find your people. Find room to breathe."
    assert_select "h1 em.lp-accent", "breathe."
    assert_select ".lp-eyebrow", text: /Open to everyone/i
    assert_select ".lp-lede", text: /Everyday conversation about relationships, work and purpose/
    assert_select ".lp-hero .lp-join a[href=?]", new_user_registration_path, text: /Join free/
    assert_select "a[href=?]", new_user_session_path, text: "Sign in"
    assert_select "a[href=?]", root_path(browse: 1), text: "Look around first"
    assert_select ".lp-nav a.eg-give[href=?]", donation_path
    assert_select ".lp-final a.lp-give[href=?]", donation_path
    assert_select ".lp-tile", count: 4
    assert_select ".lp-footer a[href=?]", about_path
    assert_select ".lp-footer a[href=?]", privacy_path
    assert_select ".lp-footer a[href=?]", terms_path
    assert_select ".lp-footer a[href=?]", child_safety_path
    assert_select ".home-feed-card", false
    assert_select "nav.fc-topbar", false
    # Link previews still work on "/".
    assert_select "meta[property='og:title'][content*=?]", "Brethreign"
    assert_select "meta[property='og:description'][content*=?]", "kind community"
    assert_select "meta[property='og:image']"
  end

  test "the welcome page is the short version: one phone, four tiles, no films, chips or marquees" do
    get root_path

    assert_select ".lp-nav svg.br-logo"
    assert_select ".lp-hero-art .lp-phone img", count: 2 # the feed in front, a Room behind: the community itself
    assert_select ".lp-float", false
    assert_select ".lp-marquee", false
    assert_select ".lp-films", false
    assert_select ".lp-tile[data-tile]", 4
    %w[feed rooms pages prayer].each { |key| assert_select ".lp-tile[data-tile=?] img[loading=lazy][width][height]", key }
    # The hero has one clear way in; the store badges live in the final band.
    assert_select ".lp-hero .sb-badge", false
    assert_select ".lp-hero a[href=?]", app_download_path(ref: "landing-hero"), text: "Get the app"
    assert_select ".sb-badge", 2
    assert_select ".lp-nav a[href=?]", pathways_path, text: "Careers"
    assert_select ".lp-footer a[href=?]", pathways_path
    # In-page links all land on a section that exists.
    css_select(".lp-links a[href^='#']").each { |a| assert_select a["href"] }
    assert_select "[data-guest-gate-allow].lp"
  end

  test "the welcome page says it is gathering momentum, with no member count" do
    create_member("welcome_second")
    gone = create_member("welcome_gone")
    gone.update!(active: false)
    banned = create_member("welcome_banned")
    UserRiskProfile.find_or_initialize_by(user: banned).update!(risk_level: :banned)
    Ahoy::Visit.create!(visit_token: "v1", visitor_token: "t1", user_id: @member.id, country: "US", started_at: Time.current)
    Ahoy::Visit.create!(visit_token: "v2", visitor_token: "t2", user_id: @member.id, country: "NG", started_at: Time.current)
    Ahoy::Visit.create!(visit_token: "v3", visitor_token: "t3", user_id: banned.id, country: "GB", started_at: Time.current)
    Ahoy::Visit.create!(visit_token: "v4", visitor_token: "t4", user_id: nil, country: "FR", started_at: Time.current)

    members = LandingNumbers.members_scope.count
    assert_equal User.count - 1, members, "everyone who joined counts, except the banned member"
    assert LandingNumbers.members_scope.exists?(gone.id)

    get root_path
    # The page says it's growing, without a head count, a goal bar or "you could be #N".
    assert_select "[data-testid=landing-numbers]", text: /gathering momentum/
    assert_select "[data-testid=member-count]", false
    assert_select ".lp-progress", false
    assert_no_match(/You could be|Help us reach/, response.body)
    assert_select "[data-testid=country-count]", "2" # US and NG; not the banned member's GB or a guest's FR
    assert_no_match(/\b13 nations\b|strong\./, response.body)
  end

  test "the welcome page offers both apps: in the hero, the final band, the nav and the pop-up" do
    get root_path

    assert_select ".lp-final a.sb-badge[href=?]", AppDownloadsController::PLAY
    assert_select ".lp-final a.sb-badge[href=?]", AppDownloadsController::APP_STORE
    assert_select ".lp-hero a[href=?]", app_download_path(ref: "landing-hero")
    assert_select ".lp-prompt a[href=?]", app_download_path(ref: "landing-prompt")
    assert_select ".lp-nav a[href=?]", app_download_path, text: "Get the app"
    assert_select "form[action=?]", waitlist_path, false # both apps are out: no waitlist form on the homepage
  end

  test "the welcome page reuses the Google button when Google sign-in is set up" do
    with_env("GOOGLE_CLIENT_ID" => "id", "GOOGLE_CLIENT_SECRET" => "secret") do
      get root_path
      assert_select ".lp-google .google-auth-button", text: /Continue with Google/
    end
  end

  test "Look around first shows the public feed" do
    get root_path(browse: 1)

    assert_response :success
    assert_select ".lp", false
    assert_select ".home-feed-card", minimum: 1
    assert_select "a[href=?]", post_path(@post)
    # The guest Feed links keep the visitor in the feed, not back at the welcome page.
    assert_select ".eg-pills a[href=?]", root_path(browse: 1)
  end

  test "signed-in members still go straight to their feed" do
    sign_in @member
    get root_path
    assert_redirected_to feed_path
  end

  test "the apps keep opening / straight into the public feed" do
    get root_path, headers: { "User-Agent" => APP_UA }

    assert_response :success
    assert_select ".lp", false
    assert_select ".home-feed-card", minimum: 1
  end

  test "shared links stay public" do
    get post_path(@post)
    assert_response :success
    [ privacy_path, terms_path, child_safety_path, about_path ].each do |path|
      get path
      assert_response :success, path
    end
  end

  private

  def with_env(vars)
    old = vars.keys.index_with { |k| ENV[k] }
    vars.each { |k, v| ENV[k] = v }
    yield
  ensure
    old.each { |k, v| ENV[k] = v }
  end

  test "a request for JSON at / still gets the welcome page instead of a crash" do
    get root_path, headers: { "Accept" => "application/json" }
    assert_response :success
    assert_equal "text/html", response.media_type
  end

  test "the guest feed mixes authors instead of one long run" do
    mk = ->(n) { User.create!(username: "mix#{n}", email: "mix#{n}@example.com", password: SecureRandom.base58(16)) }
    busy = mk.call(1)
    others = [ mk.call(2), mk.call(3), mk.call(4) ]
    6.times { |i| Post.create!(user: busy, title: "Busy #{i}", content: "Busy post #{i}", status: :published, published_at: i.minutes.ago) }
    others.each_with_index { |u, i| 2.times { |j| Post.create!(user: u, title: "Other #{i}#{j}", content: "Other post #{i}#{j}", status: :published, published_at: (10 + i * 2 + j).minutes.ago) } }
    get root_path(browse: 1)
    assert_response :success
    stream = Nokogiri::HTML(response.body).at_css("section.home-feed-stream")
    order = stream.css("article.home-feed-card .home-author-copy strong").map { |n| n.text.strip }
    assert order.size >= 6, "expected the feed cards, got #{order.inspect}"
    runs = order.chunk_while { |a, b| a == b }.map(&:size)
    assert runs.max <= 2, "longest run was #{runs.max}: #{order.inspect}"
  end

  test "in December, Happening now shows today's Advent door and #31DaysOfGrateful" do
    travel_to Time.zone.parse("2026-12-05 10:00") do
      get root_path
      assert_select "[data-testid=landing-happening]" do
        assert_select ".lp-hn-card.is-advent a[href=?]", advent_path, text: /door 5/
        assert_select ".lp-hn-card.is-grateful a[href=?]", grateful_path, text: /day 5/
      end
    end
    travel_to Time.zone.parse("2027-03-05 10:00") do
      get root_path
      assert_select "[data-testid=landing-happening]", false
    end
  end

  test "the pinned Join bar and the pop-up are on the page, closed until needed" do
    get root_path
    assert_select ".lp-sticky[hidden] a[href=?]", new_user_registration_path
    assert_select ".lp-prompt[hidden][role=dialog]" do
      assert_select "a[href=?]", new_user_registration_path(utm_source: "landing-prompt")
      assert_select "button.lp-prompt-later", "Not now"
    end
  end

  test "taps are counted, only the known ones" do
    browser = { "User-Agent" => "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 Version/18.0 Mobile/15E148 Safari/604.1" }
    assert_difference -> { Ahoy::Event.where(name: "Landing: prompt_join").count }, 1 do
      post landing_track_path, params: { event: "prompt_join" }, headers: browser
    end
    assert_response :no_content
    assert_no_difference -> { Ahoy::Event.count } do
      post landing_track_path, params: { event: "anything_else" }, headers: browser
    end
  end
end
