# frozen_string_literal: true

require "test_helper"

# /developers: the public API docs, and the links that lead people to them.
class DevelopersPageTest < ActionDispatch::IntegrationTest
  test "signed-out visitors can read the docs, and the token button leads to sign in then Settings > API" do
    get developers_path

    assert_response :success
    assert_select "title", /Brethreign API/
    assert_select "meta[name=description][content*=?]", "GoHighLevel"
    assert_select "h1", "Post to Brethreign from your own tools"
    assert_select "a[data-testid=dev-get-token][href=?]", settings_api_tokens_path

    get settings_api_tokens_path
    assert_redirected_to new_user_session_path
  end

  test "/api sends people to the docs" do
    get "/api"
    assert_redirected_to "/developers"
  end

  test "covers auth, both endpoints, errors, limits, tools and the changelog" do
    get developers_path
    body = css_select(".dev-page").text

    %w[quickstart auth create-post check-token errors duplicates images limits tools safety faq changelog gohighlevel].each do |id|
      assert_select "##{id}", 1, "missing section ##{id}"
    end
    assert_select ".dev-toc--side a[href='#errors']"
    assert_select "details.dev-toc--phone a[href='#errors']"

    [ "Authorization", "Bearer brk_", "X-Brethreign-Token", "Idempotency-Key", "/api/v1/posts", "/api/v1/me",
      "Custom Webhook", "Webhooks by Zapier", "HTTP Request", "Make a request", "requests.post", "fetch(" ].each do |text|
      assert_includes body, text
    end
    %w[400 401 403 422 429 201 200].each { |status| assert_includes body, status }
    assert_includes body, "30 an hour, and 5 a minute"
    assert_includes body, "120 every 5 minutes"
    assert_includes body, "#{Post::MAX_IMAGES} picture links"
    assert_not_includes body, "—"
  end

  test "documents every field the posts endpoint reads, and the fields it answers with" do
    get developers_path
    fields = css_select("[data-testid=dev-fields] tr").map { |row| row.css("td").first&.text }.compact
    fields_text = css_select("[data-testid=dev-fields], #manage-posts, #schedule").text

    source = Rails.root.join("app/controllers/api/v1/posts_controller.rb").read
    read = source.scan(/params\[:(\w+)\]/).flatten.uniq
    assert read.any?
    read.each { |name| assert_includes fields_text, name, "the docs don't explain `#{name}`" }
    assert_equal %w[content title image_urls link page publish_at], fields

    body = response.body
    %w[id url status posts_as duplicate username handle next_cursor held_for_review deleted].each { |key| assert_includes body, key }
  end

  test "the works-with strip names the tools, says it isn't only GoHighLevel, and disclaims affiliation" do
    get developers_path

    chips = css_select("[data-testid=dev-works-with] li").map { |li| li.text.squish }
    assert_equal [ "GoHighLevel", "Zapier", "Make", "n8n", "{ } Your own app or script" ], chips
    css_select("[data-testid=dev-works-with] img").each { |img| assert img["alt"].present? }
    assert_includes response.body, "isn't affiliated with these companies"
    assert_includes response.body, "any tool that can send a web request"
    assert_includes response.body, "Is it only for GoHighLevel?"
  end

  test "each code sample has a Copy button" do
    get developers_path

    blocks = css_select("figure.dev-code-block[data-controller=dev-code]")
    assert blocks.size >= 8
    blocks.each { |block| assert block.at_css("button[data-action='dev-code#copy']") }
  end

  test "the home page footers, the feed and the account menu link the docs" do
    get root_path
    assert_select "a[href=?]", developers_path
    get classic_home_path
    assert_select "a[href=?]", developers_path

    member = create_member("api_menu", welcomed_at: Time.current, seen_release_id: Announcement.maximum(:id).to_i,
                                       created_at: 30.days.ago)
    sign_in member
    get feed_path
    assert_select ".sx-rail-links a[href=?]", developers_path
    assert_select "a[data-testid=menu-api][href=?]", developers_path
  end

  test "Settings > API shows a starter card until the member has a token" do
    member = create_member("api_intro", welcomed_at: Time.current, seen_release_id: Announcement.maximum(:id).to_i,
                                        created_at: 30.days.ago)
    sign_in member

    get settings_api_tokens_path
    assert_select "[data-testid=api-intro] a[href=?]", developers_path

    ApiToken.issue!(user: member, name: "Zapier")
    get settings_api_tokens_path
    assert_select "[data-testid=api-intro]", 0
    assert_select "a[href=?]", developers_path
  end

  test "the docs are in the sitemap" do
    get pages_sitemap_path
    assert_includes response.body, developers_url
  end
end
