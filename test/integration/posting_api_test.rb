# frozen_string_literal: true

require "test_helper"
require "minitest/mock"

# The posting API: members post from GoHighLevel, Zapier, Make or scripts
# with a personal token. Images are "downloaded" from a stubbed fetcher.
class PostingApiTest < ActionDispatch::IntegrationTest
  PNG = Rails.root.join("public/icon.png").binread

  setup do
    ENV["AI_MODERATION_STUB"] = "1"
    @member = create_member("api_member", created_at: 30.days.ago)
    @token = ApiToken.issue!(user: @member, name: "GoHighLevel")
    @page = Page.create!(name: "Harvest Hub", handle: "harvesthub", category: "church", created_by: @member)
    @page.memberships.create!(user: @member, role: :owner, status: :active)
  end

  teardown { ENV.delete("AI_MODERATION_STUB") }

  def auth(token = @token.plain_token) = { "Authorization" => "Bearer #{token}" }

  def post_json(body, headers: auth)
    post api_v1_posts_path, params: body.to_json, headers: headers.merge("Content-Type" => "application/json")
  end

  def json = response.parsed_body

  # Every link "downloads" as the test PNG, except ones containing "bad".
  def with_images(&block)
    fake = lambda do |url|
      raise RemoteImageFetcher::Error, "points to a private network" if url.include?("bad")

      RemoteImageFetcher::Result.new(io: StringIO.new(PNG), filename: "pic.png", content_type: "image/png")
    end
    RemoteImageFetcher.stub(:fetch, fake, &block)
  end

  test "GET /me shows the member and the pages they can post as" do
    get api_v1_me_path, headers: auth

    assert_response :success
    assert_equal "api_member", json.dig("user", "username")
    assert_equal [ "harvesthub" ], json["pages"].map { |p| p["handle"] }
    assert_equal "GoHighLevel", json.dig("token", "name")
    assert_not_nil @token.reload.last_used_at
  end

  test "the X-Brethreign-Token header works too" do
    get api_v1_me_path, headers: { "X-Brethreign-Token" => @token.plain_token }
    assert_response :success
  end

  test "missing, unknown and revoked tokens get a 401 in JSON" do
    get api_v1_me_path
    assert_response :unauthorized
    assert_match(/API token/, json["error"])

    post_json({ content: "hello" }, headers: auth("brk_#{'z' * 40}"))
    assert_response :unauthorized

    @token.revoke!
    post_json({ content: "hello" })
    assert_response :unauthorized
    assert_equal "application/json", response.media_type
  end

  test "a signed-in browser session is not enough" do
    sign_in @member
    post_json({ content: "hello from a session" }, headers: {})
    assert_response :unauthorized
  end

  test "posts text as the member and returns its id and link" do
    assert_difference -> { @member.posts.count }, 1 do
      post_json({ title: "Sunday service", content: "Doors open at 9.\n\nCome as you are." })
    end

    assert_response :created
    created = Post.find(json["id"])
    assert_equal post_url(created), json["url"]
    assert_equal "api_member", json["posts_as"]
    assert created.published?
    assert created.kind_breath?
    assert_nil created.page
    assert_equal "Sunday service", created.title
    assert_includes created.content.to_plain_text, "Doors open at 9."
    assert_includes created.content.to_plain_text, "Come as you are."
  end

  test "text is escaped, not run as HTML" do
    post_json({ content: "<script>alert(1)</script> hi" })

    assert_response :created
    body = Post.find(json["id"]).content.body.to_html
    assert_not_includes body, "<script>"
    assert_includes Post.find(json["id"]).content.to_plain_text, "<script>alert(1)</script> hi"
  end

  test "`text` works in place of `content`, and a link goes at the end" do
    post_json({ text: "New sermon is up", link: "https://example.com/sermon" })

    assert_response :created
    plain = Post.find(json["id"]).content.to_plain_text
    assert_includes plain, "New sermon is up"
    assert plain.strip.end_with?("https://example.com/sermon")
  end

  test "attaches images from links, as a list or comma-separated" do
    with_images do
      post_json({ content: "Flyers", image_urls: [ "https://cdn.example.com/a.png", "https://cdn.example.com/b.png" ] })
      assert_response :created
      assert_equal 2, Post.find(json["id"]).images.count

      post_json({ content: "One more", image_urls: "https://cdn.example.com/c.png, https://cdn.example.com/d.png" })
      assert_response :created
      assert_equal 2, Post.find(json["id"]).images.count
    end
  end

  test "posts as a page: the token's page, or one named in the request" do
    page_token = ApiToken.issue!(user: @member, name: "As the page", page: @page)
    post_json({ content: "From the page token" }, headers: auth(page_token.plain_token))
    assert_response :created
    assert_equal @page, Post.find(json["id"]).page
    assert_equal "harvesthub", json["posts_as"]

    post_json({ content: "Named in the request", page: "@HarvestHub" })
    assert_response :created
    assert_equal @page, Post.find(json["id"]).page
  end

  test "can't post as a page the member doesn't run" do
    other = Page.create!(name: "Not Mine", handle: "notmine", category: "church", created_by: create_member("someone_else"))

    assert_no_difference -> { Post.count } do
      post_json({ content: "Sneaky", page: "notmine" })
    end
    assert_response :unprocessable_entity
    assert_match(/can't post as @notmine/, json["error"])
    assert_not_nil other
  end

  test "a token for a page the member has left stops posting as it" do
    page_token = ApiToken.issue!(user: @member, name: "Old page", page: @page)
    @page.memberships.find_by!(user: @member).destroy

    assert_no_difference -> { Post.count } do
      post_json({ content: "Still here?" }, headers: auth(page_token.plain_token))
    end
    assert_response :unprocessable_entity
    assert_match(/no longer help run/, json["error"])
  end

  test "empty posts, bad links and too many images are refused with readable errors" do
    post_json({ content: "   " })
    assert_response :unprocessable_entity
    assert_match(/content can't be blank/, json["error"])

    post_json({ content: "Hi", link: "javascript:alert(1)" })
    assert_response :unprocessable_entity
    assert_match(/link must start with/, json["error"])

    urls = (1..(Post::MAX_IMAGES + 1)).map { |i| "https://cdn.example.com/#{i}.png" }
    post_json({ content: "Too many", image_urls: urls })
    assert_response :unprocessable_entity
    assert_match(/at most #{Post::MAX_IMAGES}/, json["error"])
  end

  test "an image that can't be used stops the post and says which one" do
    with_images do
      assert_no_difference -> { Post.count } do
        post_json({ content: "Pics", image_urls: [ "https://cdn.example.com/ok.png", "https://bad.example.com/x.png" ] })
      end
    end
    assert_response :unprocessable_entity
    assert_equal [ "Image 2 points to a private network." ], json["details"]
  end

  test "the post follows the same rules as the composer" do
    post_json({ content: "you are a f*cking fool" })
    assert_response :unprocessable_entity
    assert_includes json["details"], CleanLanguage::MESSAGE

    post_json({ content: "Hi", title: "x" * 201 })
    assert_response :unprocessable_entity
    assert_match(/Title/, json["error"])
  end

  test "a token without posts:write can't post" do
    @token.update!(scopes: "read")
    post_json({ content: "hello" })
    assert_response :forbidden
  end

  test "a body that isn't valid JSON gets a 400" do
    post api_v1_posts_path, params: "{not json", headers: auth.merge("Content-Type" => "application/json")
    assert_response :bad_request
  end
  test "the same post sent twice (a webhook retry) is made once" do
    Rails.stub(:cache, ActiveSupport::Cache::MemoryStore.new) do
      assert_difference -> { @member.posts.count }, 1 do
        post_json({ content: "Sunday service at 10am" })
        assert_response :created
        first = json["id"]

        post_json({ content: "Sunday service at 10am" })
        assert_response :ok
        assert_equal first, json["id"]
        assert json["duplicate"]
      end

      assert_difference -> { @member.posts.count }, 1 do
        post_json({ content: "Midweek study on Wednesday" })
        assert_response :created
      end
    end
  end

  test "an Idempotency-Key makes a retry return the first post" do
    Rails.stub(:cache, ActiveSupport::Cache::MemoryStore.new) do
      headers = auth.merge("Idempotency-Key" => "ghl-run-123")
      post_json({ content: "First try" }, headers: headers)
      first = json["id"]
      assert_no_difference -> { @member.posts.count } do
        post_json({ content: "First try" }, headers: headers)
      end
      assert_equal first, json["id"]
      assert json["duplicate"]
    end
  end
end

# Rack::Attack is off in tests; switched on here to check the API limits.
class PostingApiRateLimitTest < ActionDispatch::IntegrationTest
  setup do
    ENV["AI_MODERATION_STUB"] = "1"
    Rack::Attack.enabled = true
    Rack::Attack.reset!
    @member = create_member("api_burst", created_at: 30.days.ago)
    @token = ApiToken.issue!(user: @member, name: "Busy CRM")
  end

  teardown do
    Rack::Attack.reset!
    Rack::Attack.enabled = false
    ENV.delete("AI_MODERATION_STUB")
  end

  def post_as(token)
    post api_v1_posts_path, params: { content: "Burst #{SecureRandom.hex(3)}" }.to_json,
                            headers: { "Authorization" => "Bearer #{token}", "Content-Type" => "application/json" }
    response.status
  end

  test "a token can post 5 times a minute, then gets a 429 in JSON" do
    travel_to Time.zone.at(1_800_000_010)
    statuses = 6.times.map { post_as(@token.plain_token) }

    assert_equal [ 201 ] * 5, statuses.first(5)
    assert_equal 429, statuses.last
    assert_equal "application/json", response.media_type
    assert_match(/Too many requests/, response.parsed_body["error"])

    # Another member's token has its own count.
    other = ApiToken.issue!(user: create_member("api_other", created_at: 30.days.ago), name: "Other")
    assert_equal 201, post_as(other.plain_token)
  end

  test "a token can post 30 times an hour" do
    travel_to Time.zone.at(1_800_000_000 - (1_800_000_000 % 3600) + 10)
    statuses = 31.times.map do |i|
      travel_to Time.zone.at(1_800_000_000 - (1_800_000_000 % 3600) + 10 + (i * 61)) # one a minute, under the burst limit
      post_as(@token.plain_token)
    end

    assert_equal [ 201 ] * 30, statuses.first(30)
    assert_equal 429, statuses.last
  end
end
