# frozen_string_literal: true

require "test_helper"

# The desktop Messages chip: on every page but the Inbox, its drawer lists
# recent chats, and a chat opens inside it.
class InboxChipTest < ActionDispatch::IntegrationTest
  setup do
    @me = create_member("chip_me")
    @friend = create_member("chip_friend")
    ConnectionRequest.new(sender: @me, receiver: @friend, status: :accepted).save!(validate: false)
    @chat = Conversation.find_or_create_between!(@me, @friend)
    Message.create!(conversation: @chat, sender: @friend, body: "See you at the prayer meeting")
    sign_in @me
  end

  test "the chip is on the feed but not in the Inbox" do
    get feed_path
    assert_select "#inbox-dock[data-controller=inbox-chip][data-inbox-chip-count-value='1']"
    get conversations_path
    assert_select "#inbox-dock", 0
  end

  test "the drawer lists recent chats with unread counts and opens a chat inside it" do
    get inbox_drawer_path
    assert_response :success
    assert_select "turbo-frame#inbox-drawer"
    assert_select "[data-testid=ibx-row][href='#{conversation_path(@chat, drawer: 1)}'][data-turbo-frame=inbox-drawer]"
    assert_select ".ibx-row-unread", text: "1"
    assert_select "template[data-inbox-chip-target=faces] .msg-avatar", 1
    assert_no_match(/<html/i, response.body, "no page layout around the drawer")

    get conversation_path(@chat, drawer: 1)
    assert_response :success
    assert_select "turbo-frame#inbox-drawer .ibx-panel.is-chat"
    assert_select "turbo-frame#inbox-drawer form#new_message"
    assert_select ".msg-messages", text: /See you at the prayer meeting/
    assert_no_match(/<html/i, response.body)
    assert_not @chat.unread_for?(@me), "opening it in the drawer reads it"
  end

  test "an empty drawer offers a new message" do
    sign_in create_member("chip_new")
    get inbox_drawer_path
    assert_select ".ibx-empty a[href='#{new_conversation_path}']"
  end

  test "a chat that isn't yours can't be opened in the drawer" do
    stranger = create_member("chip_stranger")
    other = Conversation.find_or_create_between!(@friend, stranger)
    get conversation_path(other, drawer: 1)
    assert_response :not_found
  end
end
