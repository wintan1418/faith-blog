# frozen_string_literal: true

require "test_helper"

# The public feed ("/?browse=1") lists prayer and trending breaths by title;
# a breath without a title (most of them) must not break the page.
class HomeUntitledPostsTest < ActionDispatch::IntegrationTest
  test "untitled prayer and trending breaths show their opening words" do
    room = Room.create!(name: "Prayer Requests Test", description: "Pray together", is_public: true, room_type: :prayers)
    Post.create!(title: nil, content: "Please pray for my mother's surgery on Friday.", room: room, user: create_member("untitled_pray"), status: "published")

    get root_path(browse: 1)

    assert_response :success
    assert_select ".home-prayer-row strong", text: /Please pray for my mother/
  end

  test "a Page's breath shows the Page's logo, not the poster's initial" do
    owner = create_member("logo_owner")
    page = Page.create!(name: "Fix Log Test", handle: "fixlogtest", category: "community", created_by: owner, staff_override: true)
    page.memberships.create!(user: owner, role: :owner, status: :active, accepted_at: Time.current)
    page.logo.attach(io: File.open(Rails.root.join("public/icon.png")), filename: "logo.png", content_type: "image/png")
    Post.create!(title: "Fixed: something", content: "We fixed it.", user: owner, page: page, status: "published")

    get root_path(browse: 1)

    assert_select ".home-author-avatar--page img"
  end

  test "trending looks at recent breaths, not the whole history" do
    room = Room.create!(name: "Trending Test", description: "x", is_public: true, room_type: :general)
    author = create_member("trend_author")
    old = Post.create!(title: "Ancient favourite", content: "Grace.", room: room, user: author, status: "published")
    old.update_columns(published_at: 60.days.ago, likes_count: 500, comments_count: 300)
    fresh = Post.create!(title: "This week's word", content: "Peace.", room: room, user: author, status: "published")
    fresh.update_columns(likes_count: 2)

    get root_path(browse: 1)

    assert_select ".home-trend-row strong", text: /This week's word/
    assert_select ".home-trend-row strong", text: /Ancient favourite/, count: 0
  end

  test "a broken cache doesn't take the guest page down" do
    broken = Object.new
    def broken.read(*) = raise("cache down")
    def broken.write(*, **) = raise("cache down")
    def broken.method_missing(*) = nil
    def broken.respond_to_missing?(*) = true
    original = Rails.cache
    Rails.cache = broken
    get root_path(browse: 1)
    assert_response :success
  ensure
    Rails.cache = original
  end
end
