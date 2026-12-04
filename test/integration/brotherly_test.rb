require "test_helper"

# Brotherly, the composer's writing helper: fix, polish or rewrite the draft,
# five times a day per member; a use counts only when Brotherly answered.
class BrotherlyTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    @member = create_member("bro_writer")
    sign_in @member
  end

  def ai_reply(text:, changes: [], tips: [], note: "Nicely said.")
    body = { text: text, changes: changes, tips: tips, note: note }.to_json
    { "content" => [ { "type" => "text", "text" => body } ] }
  end

  test "fixes the draft and counts the use" do
    reply = ai_reply(text: "I thank God for this community.", changes: [ { from: "i thank god", to: "I thank God" } ])
    Ai::Moderation::Client.stub(:call, ->(**) { reply }) do
      post brotherly_posts_path, params: { content: "i thank god for this comunity", mode: "fix" }, as: :json
    end
    assert_response :success
    data = response.parsed_body
    assert data["ok"]
    assert_equal "I thank God for this community.", data["text"]
    assert_equal [ { "from" => "i thank god", "to" => "I thank God" } ], data["changes"]
    assert_equal 4, data["remaining"]
    assert_equal 1, BrotherlyUse.used_today(@member)
  end

  test "five a day, then a kind no" do
    Ai::Moderation::Client.stub(:call, ->(**) { ai_reply(text: "Fixed.") }) do
      5.times { post brotherly_posts_path, params: { content: "some words here", mode: "polish" }, as: :json }
      assert_equal 0, response.parsed_body["remaining"]
      post brotherly_posts_path, params: { content: "some words here", mode: "rewrite" }, as: :json
    end
    assert_response :too_many_requests
    assert_match(/5 for today/, response.parsed_body["error"])
    assert_equal 5, BrotherlyUse.used_today(@member)
  end

  test "a new day brings five more" do
    BrotherlyUse.create!(user: @member, day: BrotherlyUse.today - 1, uses: 5)
    assert_equal 5, BrotherlyUse.remaining(@member)
  end

  test "when the AI can't answer, nothing is counted" do
    Ai::Moderation::Client.stub(:call, ->(**) { raise Ai::Moderation::Client::ApiError, "busy" }) do
      post brotherly_posts_path, params: { content: "some words here", mode: "fix" }, as: :json
    end
    assert_response :service_unavailable
    assert_match(/won't count/, response.parsed_body["error"])
    assert_equal 0, BrotherlyUse.used_today(@member)
  end

  test "needs a few words, and keeps the writer's paragraphs" do
    post brotherly_posts_path, params: { content: "hi", mode: "fix" }, as: :json
    assert_response :unprocessable_entity

    seen = nil
    Ai::Moderation::Client.stub(:call, ->(user:, **) { seen = user; ai_reply(text: "ok") }) do
      post brotherly_posts_path, params: { content: "<div>First line here</div><div><br></div><div>Second paragraph</div>", mode: "rewrite" }, as: :json
    end
    assert_match(/First line here\n+Second paragraph/, seen)
    assert_match(/Mode: rewrite/, seen)
  end

  test "signed-out visitors can't use it" do
    sign_out @member
    post brotherly_posts_path, params: { content: "some words here", mode: "fix" }, as: :json
    assert_includes [ 302, 401 ], response.status
  end

  test "the composer shows the Brotherly button with today's allowance" do
    get new_post_path
    assert_response :success
    assert_select "[data-composer-assistant-brotherly-left-value='5']"
    assert_select "button.eg-brotherly-btn", text: /Brotherly/
  end
end
