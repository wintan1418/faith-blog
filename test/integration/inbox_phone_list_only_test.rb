# frozen_string_literal: true

require "test_helper"

# Phones and the apps show the Inbox as a list only. Building the newest chat
# beside it (hidden on phones) made the list freeze after coming back from a
# chat, so they no longer get it. Computers still see the chat beside the list.
class InboxPhoneListOnlyTest < ActionDispatch::IntegrationTest
  ANDROID_APP = "Mozilla/5.0 (Linux; Android 15; Pixel 9) AppleWebKit/537.36 Mobile Safari/537.36 Brethreign/1.0.29; NativeShare; Hotwire Native Android; Turbo Native Android"
  PHONE = "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 Mobile/15E148 Safari/604.1"
  COMPUTER = "Mozilla/5.0 (Macintosh; Intel Mac OS X 14_0) AppleWebKit/605.1.15 Version/18.0 Safari/605.1.15"

  setup do
    @me = create_member("list_me", welcomed_at: Time.current, tour_completed_at: Time.current)
    @friend = create_member("list_friend")
    @conversation = Conversation.find_or_create_between!(@me, @friend)
    @conversation.messages.create!(sender: @friend, body: "Hello there")
    sign_in @me
  end

  test "a computer sees the newest chat beside the list" do
    get conversations_path, headers: { "User-Agent" => COMPUTER }
    assert_response :success
    assert_select "#msg_rows .msg-row", minimum: 1
    assert_select "textarea[name='message[body]']", 1
  end

  test "a phone browser gets the list only" do
    get conversations_path, headers: { "User-Agent" => PHONE }
    assert_response :success
    assert_select "#msg_rows .msg-row", minimum: 1
    assert_select "textarea[name='message[body]']", 0
  end

  test "the app gets the list only" do
    get conversations_path, headers: { "User-Agent" => ANDROID_APP }
    assert_response :success
    assert_select "#msg_rows .msg-row", minimum: 1
    assert_select "textarea[name='message[body]']", 0
  end

  test "the app's chat layer starts on a light empty page" do
    get native_chat_layer_path, headers: { "User-Agent" => ANDROID_APP }
    assert_response :success
    assert_select ".chat-layer-blank", 1
    assert_select "#msg_rows", 0
  end
end
