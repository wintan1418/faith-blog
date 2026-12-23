# frozen_string_literal: true

require "test_helper"
require "minitest/mock"

# API v1.1: list, read, edit, delete and schedule breaths; read-only tokens;
# JSON errors everywhere.
class PostingApiManageTest < ActionDispatch::IntegrationTest
  PNG = Rails.root.join("public/icon.png").binread

  setup do
    ENV["AI_MODERATION_STUB"] = "1"
    @member = create_member("api_manager", created_at: 30.days.ago)
    @token = ApiToken.issue!(user: @member, name: "Zapier")
    @other = create_member("someone_else", created_at: 30.days.ago)
  end

  teardown { ENV.delete("AI_MODERATION_STUB") }

  def auth(token = @token.plain_token) = { "Authorization" => "Bearer #{token}", "Content-Type" => "application/json" }
  def json = response.parsed_body

  def make(content = "A breath from the API", **extra)
    post api_v1_posts_path, params: { content: content, **extra }.to_json, headers: auth
    assert_response :created, response.body
    json
  end

  test "list shows the token's posts, newest first, with a cursor" do
    3.times { |i| make("Breath number #{i}") }
    other_post = create_post_for(@other)

    get api_v1_posts_path(limit: 2), headers: auth
    assert_response :success
    assert_equal 2, json["posts"].size
    assert_match(/number 2/, json["posts"].first["content"])
    assert json["next_cursor"].present?

    get api_v1_posts_path(limit: 2, cursor: json["next_cursor"]), headers: auth
    assert_equal 1, json["posts"].size
    assert_nil json["next_cursor"]
    assert_not_includes json["posts"].map { |p| p["id"] }, other_post.id
  end

  test "show returns a post, and someone else's is a JSON 404" do
    made = make
    get api_v1_post_path(made["id"]), headers: auth
    assert_response :success
    assert_equal "A breath from the API", json["content"]
    assert_equal "published", json["status"]

    get api_v1_post_path(create_post_for(@other).id), headers: auth
    assert_response :not_found
    assert_equal "not_found", json["code"]
  end

  test "edit changes only what's sent" do
    made = make("First words", title: "Keep me")
    patch api_v1_post_path(made["id"]), params: { content: "Better words" }.to_json, headers: auth
    assert_response :success
    assert_equal "Better words", json["content"]
    assert_equal "Keep me", json["title"]
  end

  test "edit with a bad value says what's wrong" do
    made = make
    patch api_v1_post_path(made["id"]), params: { title: "x" * 201 }.to_json, headers: auth
    assert_response :unprocessable_entity
    assert_match(/title is too long/i, json["error"])
  end

  test "delete removes the post" do
    made = make
    delete api_v1_post_path(made["id"]), headers: auth
    assert_response :success
    assert json["deleted"]
    assert_nil Post.find_by(id: made["id"])
  end

  test "publish_at schedules a breath, and status published puts it out now" do
    at = 2.days.from_now.utc.change(usec: 0)
    made = make("Later", publish_at: at.iso8601)
    assert_equal "scheduled", made["status"]
    assert_equal at.iso8601, Time.iso8601(made["publish_at"]).utc.iso8601

    patch api_v1_post_path(made["id"]), params: { status: "published" }.to_json, headers: auth
    assert_equal "published", json["status"]
    assert_nil json["publish_at"]
  end

  test "publish_at in the past or not a time is refused" do
    post api_v1_posts_path, params: { content: "x", publish_at: 1.hour.ago.iso8601 }.to_json, headers: auth
    assert_response :unprocessable_entity
    assert_match(/future/, json["error"])

    post api_v1_posts_path, params: { content: "x", publish_at: "tomorrow" }.to_json, headers: auth
    assert_match(/ISO 8601/, json["error"])
  end

  test "a read-only token can list but not post, edit or delete" do
    made = make
    reader = ApiToken.issue!(user: @member, name: "Dashboard", access: "read")
    get api_v1_posts_path, headers: auth(reader.plain_token)
    assert_response :success

    post api_v1_posts_path, params: { content: "nope" }.to_json, headers: auth(reader.plain_token)
    assert_response :forbidden
    assert_equal "forbidden", json["code"]

    delete api_v1_post_path(made["id"]), headers: auth(reader.plain_token)
    assert_response :forbidden
  end

  test "an old write-only token can't read" do
    @token.update!(scopes: "posts:write")
    get api_v1_posts_path, headers: auth
    assert_response :forbidden
    assert_match(/read posts/, json["error"])
  end

  test "unknown API paths answer in JSON" do
    get "/api/v1/nothing-here", headers: auth
    assert_response :not_found
    assert_equal "application/json", response.media_type
    assert_equal "not_found", json["code"]
  end

  private

  def create_post_for(user)
    user.posts.create!(title: "Theirs", content: "<div>Not yours</div>", kind: :breath, status: :published,
                       moderation_status: :approved)
  end
end
