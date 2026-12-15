# frozen_string_literal: true

require "test_helper"

# Breaths made inside a room are read in that room, not on the main feed,
# unless the member switches them on. Prayer requests and Toons always stay.
class RoomsOutOfFeedTest < ActionDispatch::IntegrationTest
  setup do
    FeedController.rooms_stay_in_rooms = true
    ENV["AI_MODERATION_STUB"] = "1"
    pw = "Pw-#{SecureRandom.hex(8)}"
    @reader = User.create!(username: "rof_reader", email: "rof_reader@example.com", password: pw)
    @author = User.create!(username: "rof_author", email: "rof_author@example.com", password: pw)
    lounge = Room.create!(name: "Rof Lounge", description: "x", room_type: :general, is_public: true)
    prayers = Room.create!(name: "Rof Prayers", description: "x", room_type: :prayers, is_public: true)
    @open_post = breath("An open breath", room: nil)
    @room_post = breath("A lounge breath", room: lounge)
    @prayer_post = breath("Please pray for me", room: prayers)
    toons = Room.create!(name: "Toons", description: "x", room_type: :general, is_public: true)
    @toon_post = breath("Acts 2.0 · Episode 2", room: toons)
    sign_in @reader
  end

  def breath(title, room:)
    Post.create!(user: @author, room: room, title: title, content: "Body of #{title}", status: :published,
                 moderation_status: :approved, published_at: 2.hours.ago)
  end

  test "the main feed leaves room posts out, keeps prayer requests, and points to Rooms" do
    get feed_path
    assert_response :success
    assert_select "#post_#{@open_post.id}"
    assert_select "#post_#{@prayer_post.id}"
    assert_select "#post_#{@toon_post.id}", true, "Toons episodes are for everyone, so they stay in the feed"
    assert_select "#post_#{@room_post.id}", false
    assert_select "a[data-testid=rooms-row][href=?]", rooms_path, text: /1 new breath/
    # Phones show the same count as a pill inside the Today card.
    assert_select ".eg-today a[data-testid=rooms-pill][href=?]", rooms_path, text: /1\s+new in Rooms/
  end

  test "switching Rooms on in the picker brings room posts back, and it sticks" do
    patch settings_feed_path, params: { mode: "everything", rooms: "1" }
    assert @reader.reload.rooms_in_feed?
    assert_empty @reader.feed_mix
    get feed_path
    assert_select "#post_#{@room_post.id}"
    assert_select "a[data-testid=rooms-row]", false

    patch settings_feed_path, params: { mode: "everything" }
    assert_not @reader.reload.rooms_in_feed?
    get feed_path
    assert_select "#post_#{@room_post.id}", false
  end

  test "the room itself still shows its posts" do
    get room_path(@room_post.room)
    assert_response :success
    assert_match "A lounge breath", response.body
  end
end
