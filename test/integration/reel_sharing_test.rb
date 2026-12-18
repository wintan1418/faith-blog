# frozen_string_literal: true

require "test_helper"

class ReelSharingTest < ActionDispatch::IntegrationTest
  include ReelHelpers

  setup do
    @admin = create_member("rs_admin", role: :admin)
    @me = create_member("rs_me")
    @friend = create_member("rs_friend")
    @stranger = create_member("rs_stranger")
    ConnectionRequest.insert!({ sender_id: @friend.id, receiver_id: @me.id, status: ConnectionRequest.statuses[:accepted],
                                created_at: Time.current, updated_at: Time.current })
    @reel = published_reel(@admin, caption: "A long caption about work and faith")
  end

  test "the player's share sheet links to send and to status" do
    get reels_path
    assert_select "[data-testid=reel-share-sheet]"
    item = css_select("[data-testid=reel]").first
    assert_equal recipients_reel_path(@reel), item["data-send-url"]
    assert_equal new_status_share_path(type: "Reel", id: @reel.id), item["data-status-url"]
  end

  test "send to people lists only connections" do
    sign_in @me
    get recipients_reel_path(@reel)
    assert_response :success
    assert_select "input[name='user_ids[]'][value=?]", @friend.id.to_s
    assert_select "input[name='user_ids[]'][value=?]", @stranger.id.to_s, count: 0
  end

  test "sending puts a playable reel in the chat, and strangers are skipped" do
    sign_in @me
    assert_difference -> { Message.count }, 1 do
      post send_to_reel_path(@reel), params: { user_ids: [ @friend.id, @stranger.id ], note: "Watch this" }
    end
    assert_redirected_to reel_path(@reel)
    message = Message.last
    assert_equal @reel, message.reel
    assert_equal "Watch this", message.body
    assert_equal "Watch this", message.quote_snippet

    sign_in @friend
    get conversation_path(message.conversation)
    assert_select "[data-testid=msg-reel] video source"
    assert_select "[data-testid=msg-reel] a[href=?]", reel_path(@reel)
  end

  test "a reel sent without a note previews as a reel" do
    sign_in @me
    post send_to_reel_path(@reel), params: { user_ids: [ @friend.id ] }
    assert_equal "🎬 Reel", Message.last.quote_snippet
  end

  test "a reel taken down shows as unavailable in the chat" do
    sign_in @me
    post send_to_reel_path(@reel), params: { user_ids: [ @friend.id ] }
    @reel.remove!
    sign_in @friend
    get conversation_path(Message.last.conversation)
    assert_select ".msg-reel-gone", text: /isn't available/
  end

  test "guests are asked to sign in before sending" do
    get recipients_reel_path(@reel)
    assert_redirected_to new_user_session_path
  end

  test "a reel on a status plays in the viewer" do
    sign_in @me
    get new_status_share_path(type: "Reel", id: @reel.id)
    assert_response :success
    post status_shares_path(type: "Reel", id: @reel.id), params: { status: { body: "Love this", audience: "connections" } }
    status = Status.where(user_id: @me.id).order(:id).last
    assert_equal @reel, status.shareable

    sign_in @friend
    get status_viewer_path(@me.username)
    data = JSON.parse(Nokogiri::HTML(response.body).at("script[data-status-viewer-target=data]").text)
    shared = data["authors"].first["statuses"].first["shared"]
    assert_equal "Reel", shared["type"]
    assert_match %r{/rails/active_storage/blobs/}, shared["video"]
    assert_equal reel_path(@reel), shared["url"]
  end

  test "an unpublished reel can't go on a status" do
    @reel.update!(moderation_status: :pending_review)
    sign_in @me
    assert_no_difference -> { Status.count } do
      post status_shares_path(type: "Reel", id: @reel.id), params: { status: { audience: "followers" } }
    end
  end
end
