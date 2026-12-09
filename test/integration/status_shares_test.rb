# frozen_string_literal: true

require "test_helper"

class StatusSharesTest < ActionDispatch::IntegrationTest
  setup do
    @sharer = create_member("ssi_sharer")
    @writer = create_member("ssi_writer")
    @friend = create_member("ssi_friend")
    ConnectionRequest.insert!({ sender_id: @friend.id, receiver_id: @sharer.id, status: ConnectionRequest.statuses[:accepted],
                                created_at: Time.current, updated_at: Time.current })
    @room = Room.create!(name: "Open Room", description: "x", is_public: true)
    @post = Post.create!(user: @writer, room: @room, title: "Morning mercies", content: "His mercies are new every morning.",
                         status: :published, moderation_status: :approved, published_at: 1.minute.ago)
  end

  test "the share menu offers Share to my Status to members" do
    sign_in @sharer
    get post_path(@post)
    assert_select "a[data-testid=share-to-status][href=?]", new_status_share_path(type: "Post", id: @post.id)
  end

  test "share with a caption, then a connection sees the breath card" do
    sign_in @sharer
    get new_status_share_path(type: "Post", id: @post.id)
    assert_response :success
    assert_select "[data-testid=share-preview]", text: /Morning mercies/
    post status_shares_path(type: "Post", id: @post.id), params: { status: { body: "Read this 🙏", audience: "connections" } }
    status = Status.where(user_id: @sharer.id).order(:id).last
    assert_redirected_to status_viewer_path(@sharer.username, status: status.id)
    assert status.kind_shared?

    sign_in @friend
    get status_viewer_path(@sharer.username)
    data = JSON.parse(Nokogiri::HTML(response.body).at("script[data-status-viewer-target=data]").text)
    s = data["authors"].first["statuses"].first
    assert_equal "shared", s["kind"]
    assert_equal post_path(@post), s["shared"]["url"]
    assert_equal "ssi_writer", s["shared"]["author"]
    assert_equal "Read this 🙏", s["body"]
  end

  test "private-room breaths are refused with a message" do
    room = Room.create!(name: "Inner", description: "x", is_public: false)
    room.room_memberships.create!(user: @sharer)
    secret = Post.create!(user: @writer, room: room, content: "Just us", status: :published, moderation_status: :approved, published_at: 1.minute.ago)
    sign_in @sharer
    get new_status_share_path(type: "Post", id: secret.id)
    assert_select "[data-testid=share-refusal]", text: /private room/
    assert_select "[data-testid=share-submit]", 0
    assert_no_difference -> { Status.count } do
      post status_shares_path(type: "Post", id: secret.id), params: { status: { audience: "followers" } }
    end
  end

  test "the viewer re-checks: a breath that went private shows as unavailable" do
    sign_in @sharer
    post status_shares_path(type: "Post", id: @post.id), params: { status: { audience: "followers" } }
    @room.update!(is_public: false)
    sign_in @friend
    get status_viewer_path(@sharer.username)
    s = JSON.parse(Nokogiri::HTML(response.body).at("script[data-status-viewer-target=data]").text)["authors"].first["statuses"].first
    assert_nil s["shared"]
  end

  test "guests and unknown types" do
    get new_status_share_path(type: "Post", id: @post.id)
    assert_redirected_to new_user_session_path
    sign_in @sharer
    get new_status_share_path(type: "User", id: @writer.id)
    assert_redirected_to feed_path
  end
end
