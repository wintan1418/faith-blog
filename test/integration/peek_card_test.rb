# frozen_string_literal: true

require "test_helper"

# The pop-up profile card over names and photos (users#peek).
class PeekCardTest < ActionDispatch::IntegrationTest
  setup do
    @me = create_member("peek_me")
    @them = create_member("peek_them")
    @them.profile.update!(bio: "Nurse in Leeds. Learning to pray before I plan.")
    @friend = create_member("peek_friend")
    [ [ @me, @friend ], [ @them, @friend ] ].each do |a, b|
      ConnectionRequest.new(sender: a, receiver: b, status: :accepted).save!(validate: false)
    end
    sign_in @me
  end

  test "the card shows who they are, their numbers, people you both know and Follow" do
    get peek_user_path(@them.username)
    assert_response :success
    assert_no_match(/<html/i, response.body)
    assert_select "[data-testid=peek-card] .pk-handle", "@peek_them"
    assert_select ".pk-bio", /Learning to pray/
    assert_select ".pk-stats a[href='#{followers_user_path(@them.username)}']"
    assert_select "[data-testid=peek-front] [data-follow-actions='#{@them.id}']"
    assert_select "[data-testid=peek-front] .pk-label", /Brethren Card\s+No\. #{format('%04d', @them.id)}/
  end

  test "the back says who you both know and what you share, and has a flip button" do
    room = Room.create!(name: "Testimonies", description: "x", room_type: :general, is_public: true)
    [ @me, @them ].each { |u| RoomMembership.create!(room: room, user: u) }

    get peek_user_path(@them.username)
    assert_select "[data-testid=peek-flip]", "What we share"
    assert_select "[data-testid=peek-back][hidden]" do
      assert_select ".pk-label-name", "You and peek_them"
      assert_select "[data-testid=peek-mutuals]", /peek_friend\s+knows you both/
      assert_select "[data-testid=peek-shared] li[data-kind=room]", "You're both in Testimonies"
      assert_select "[data-testid=peek-shared-none]", 0
      assert_select "a.pk-hello[href='#{user_path(@them.username)}']", "See profile"
      assert_select ".pk-flip-btn", "Flip back"
    end
  end

  test "people you both know but nothing shared: a friendly line; connected: Say hello" do
    ConnectionRequest.new(sender: @me, receiver: @them, status: :accepted).save!(validate: false)
    get peek_user_path(@them.username)
    assert_select "[data-testid=peek-shared]", 0
    assert_select "[data-testid=peek-shared-none]", /A hello is a good start/
    assert_select "[data-testid=peek-back] form[action=?] button", conversations_path(recipient_id: @them.id), text: "Say hello"
  end

  test "no one in common and nothing shared: no back and no flip button" do
    stranger = create_member("peek_stranger")
    get peek_user_path(stranger.username)
    assert_response :success
    assert_select "[data-testid=peek-front]"
    assert_select "[data-testid=peek-back]", 0
    assert_select "[data-testid=peek-flip]", 0
  end

  test "the ring breathes and the pulse shows only for what really happened" do
    stranger = create_member("peek_quiet", show_online_status: false)
    get peek_user_path(stranger.username)
    assert_select ".pk-avatar.is-breathing", 0
    assert_select "[data-testid=peek-streak]", 0
    assert_select "[data-testid=peek-pulse]", 0

    @them.update_columns(last_seen_at: Time.current)
    Post.create!(user: @them, kind: :breath, status: :published, content: "First light over the harbour")
    @them.update_columns(current_breath_streak: 36, streak_updated_on: Date.current)
    get peek_user_path(@them.username)
    assert_select ".pk-avatar.is-breathing"
    assert_select "[data-testid=peek-streak]", "36-day breath streak"
    assert_select "[data-testid=peek-pulse] p", "Online now · posted just now"
  end

  test "an old streak no longer breathes" do
    @them.update_columns(current_breath_streak: 9, streak_updated_on: Date.current - 3)
    get peek_user_path(@them.username)
    assert_select ".pk-avatar.is-breathing", 0
    assert_select "[data-testid=peek-streak]", 0
  end

  test "your own card offers Edit profile" do
    get peek_user_path(@me.username)
    assert_select ".pk-actions a[href='#{edit_settings_profile_path}']"
    assert_select "[data-testid=peek-mutuals]", 0
    assert_select "[data-testid=peek-back]", 0
    assert_select "[data-testid=peek-flip]", 0
  end

  test "private and blocked profiles give no card" do
    @them.profile.update!(public_profile: false)
    get peek_user_path(@them.username)
    assert_response :no_content

    @friend.profile.update!(public_profile: true)
    MessageBlock.create!(blocker: @friend, blocked: @me)
    get peek_user_path(@friend.username)
    assert_response :no_content
  end

  test "the card is on the page for signed-in members, not for visitors" do
    get feed_path
    assert_select "#peek-card[data-controller=peek]"
    sign_out @me
    get root_path
    assert_select "#peek-card", 0
  end
end
