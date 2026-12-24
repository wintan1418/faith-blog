# frozen_string_literal: true

require "test_helper"

# A Room going live: hosts open a live session, the Room glows on the Rooms
# page, the feed shows a "Join live" pill, the glass bar row offers it, and
# opening the Room counts you as joined.
class RoomLiveTest < ActionDispatch::IntegrationTest
  include GlassBarHelper

  setup do
    ENV["AI_MODERATION_STUB"] = "1"
    @room = Room.create!(name: "Friday Prayer", description: "Pray together", room_type: :prayers, is_public: true)
    @host = create_member("lv_host")
    @member = create_member("lv_member")
    @room.room_memberships.create!(user: @host, role: :moderator)
    @room.room_memberships.create!(user: @member)
  end

  def go_live(**attrs)
    @room.live_sessions.create!({ started_by: @host, title: "Friday prayer call", ends_at: 1.hour.from_now }.merge(attrs))
  end

  test "a host takes the Room live with a title, a length and a call link" do
    sign_in @host
    assert_difference -> { RoomLiveSession.count } => 1 do
      post room_live_path(@room), params: { title: "Friday prayer call", minutes: 90, link: "https://meet.google.com/abc-defg-hij" }
    end
    live = @room.live_session
    assert_equal "Friday prayer call", live.title
    assert_in_delta 90.minutes.from_now, live.ends_at, 5
    assert_equal 1, live.joins_count, "the host counts as joined"
    assert_redirected_to room_path(@room)
  end

  test "an unknown length falls back to an hour, and links must be https" do
    sign_in @host
    post room_live_path(@room), params: { minutes: 600, link: "javascript:alert(1)" }
    assert_nil @room.live_session
    assert_match "must start with https://", flash[:alert]

    post room_live_path(@room), params: { minutes: 600 }
    assert_in_delta 1.hour.from_now, @room.live_session.ends_at, 5
    assert_equal "Live in Friday Prayer", @room.live_session.title
  end

  test "members who aren't hosts can't go live" do
    sign_in @member
    assert_no_difference -> { RoomLiveSession.count } do
      post room_live_path(@room), params: { title: "Mine" }
    end
    assert_equal "Only this Room's hosts can go live.", flash[:alert]
  end

  test "one live session at a time" do
    go_live
    sign_in @host
    assert_no_difference -> { RoomLiveSession.count } do
      post room_live_path(@room)
    end
    assert_equal "This Room is already live", flash[:alert]
  end

  test "opening a live Room counts you once and shows the banner" do
    live = go_live(link: "https://meet.google.com/abc-defg-hij")
    sign_in @member
    2.times { get room_path(@room) }
    assert_equal 1, live.reload.joins_count
    assert_select ".lvr-banner .lvr-banner-title", text: "Friday prayer call"
    assert_select ".lvr-banner a[href='https://meet.google.com/abc-defg-hij'][target=_blank][rel~=noopener]", text: "Join the call"
    assert_select ".lvr-banner button", text: "End live", count: 0
  end

  test "hosts see Go live when the Room isn't live, and can end it early" do
    sign_in @host
    get room_path(@room)
    assert_select "details.lvr-start summary", text: /Go live in this Room/

    live = go_live
    get room_path(@room)
    assert_select ".lvr-banner button", text: "End live"
    delete room_live_path(@room)
    assert_not live.reload.live?
    assert_nil @room.live_session
  end

  test "the Rooms page glows the live Room with a Join live pill" do
    go_live
    get rooms_path
    assert_select ".fc-room-card.lvr-glow", count: 1 do
      assert_select ".fc-room-card-name", text: "Friday Prayer"
      assert_select ".lvr-flair", text: "Live"
      assert_select ".lvr-pill", text: /Join live/
    end
  end

  test "an ended session stops glowing" do
    go_live(ends_at: 1.minute.from_now).end!
    get rooms_path
    assert_select ".lvr-glow", count: 0
  end

  test "the feed shows a Join live pill and lists the live Room first" do
    go_live
    sign_in @member
    get feed_path
    assert_select "a.lvr-pill.is-feed[href='#{room_path(@room)}']", text: /Join live: Friday Prayer/
    assert_select ".eg-room-link.lvr-glow .eg-room-name", text: "Friday Prayer"
  end

  test "private Rooms never show as live to everyone" do
    @room.update!(is_public: false)
    go_live
    assert_empty RoomLiveSession.now
  end

  test "the glass bar row offers a live Room when there's no Live Moment" do
    live = go_live
    assert_equal({ title: "Join live: Friday Prayer", url: room_path(@room), slug: "room-live-#{live.id}", sub: "Friday prayer call" },
                 send(:find_glass_bar_live_event))
  end
end
