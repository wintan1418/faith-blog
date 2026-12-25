require "test_helper"

# After posting, the writer goes back to where they opened the composer
# (like other social apps), not to the new breath's own page.
class AfterPostingTest < ActionDispatch::IntegrationTest
  setup do
    ENV["AI_MODERATION_STUB"] = "1"
    @writer = create_member("after_writer", welcomed_at: Time.current, seen_release_id: Announcement.maximum(:id).to_i)
    sign_in @writer
  end

  teardown { ENV.delete("AI_MODERATION_STUB") }

  def breath(**post)
    { post: { content: "Grateful for today.", kind: "breath", prayer_status: "not_a_prayer", status: "published" }.merge(post) }
  end

  test "posting from the feed goes back to the feed, with the new breath on it" do
    post posts_path, params: breath, headers: { "Referer" => "http://www.example.com/feed" }
    assert_redirected_to "/feed"
    follow_redirect!
    assert_select ".fc-flash, #flash_messages", text: /Posted/
  end

  test "posting from a profile goes back to that profile" do
    post posts_path, params: breath, headers: { "Referer" => "http://www.example.com/u/after_writer?tab=posts" }
    assert_redirected_to "/u/after_writer?tab=posts"
  end

  test "the full-page composer and other sites send the writer to the feed" do
    post posts_path, params: breath, headers: { "Referer" => "http://www.example.com/posts/new" }
    assert_redirected_to feed_path
    post posts_path, params: breath(content: "Another one."), headers: { "Referer" => "https://evil.example/feed" }
    assert_redirected_to feed_path
    post posts_path, params: breath(content: "And one more.")
    assert_redirected_to feed_path
  end

  test "a breath in a room goes to that room" do
    room = Room.create!(name: "Married Room", description: "x", is_public: true)
    post posts_path, params: breath(room_id: room.id), headers: { "Referer" => "http://www.example.com/feed" }
    assert_redirected_to room_path(room)
  end

  test "in the apps, the modal composer closes and the screen under it reloads" do
    post posts_path, params: breath, headers: { "Referer" => "http://www.example.com/posts/new",
                                                "User-Agent" => "BrethReign/1.0 Hotwire Native iOS; Turbo Native iOS" }
    assert_match %r{/refresh_historical_location}, response.location
  end

  test "drafts still go to Drafts" do
    post posts_path, params: breath(status: "draft"), headers: { "Referer" => "http://www.example.com/feed" }
    assert_redirected_to drafts_path
  end
end
