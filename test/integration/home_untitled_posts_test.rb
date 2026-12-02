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

end
