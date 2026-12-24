# frozen_string_literal: true

require "application_system_test_case"

# The inbox on a computer (inbox_split_controller.js): the list and the open
# chat side by side, the arrow keys move between chats, the list keeps its
# place, and a half-written message is still there when you come back.
class InboxSplitTest < ApplicationSystemTestCase
  include Warden::Test::Helpers

  driven_by :selenium, using: :headless_chrome, screen_size: [ 1280, 820 ], options: { name: :inbox_split_chrome }

  setup do
    seen = { welcomed_at: Time.current, seen_release_id: Announcement.maximum(:id).to_i,
             tour_completed_at: Time.current, onboarding_dismissed_at: Time.current }
    @me = create_member("split_me", **seen)
    @chats = Array.new(20) do |i|
      friend = create_member("split_friend_#{i}", **seen)
      chat = Conversation.find_or_create_between!(@me, friend)
      Message.create!(conversation: chat, sender: friend, body: "Hello #{i}", created_at: i.minutes.ago)
      chat
    end
    login_as @me, scope: :user
  end

  teardown { Warden.test_reset! }

  def press(key, alt: false)
    execute_script("document.activeElement?.blur?.()") unless alt
    target = alt ? "document.querySelector('#new_message textarea')" : "document"
    execute_script("#{target}.dispatchEvent(new KeyboardEvent('keydown', { key: '#{key}', altKey: #{alt}, bubbles: true }))")
  end

  test "the list and the chat sit side by side with a keyboard hint" do
    visit conversation_path(@chats.first)
    assert_selector ".msg-list", visible: true
    assert_selector ".msg-thread", visible: true
    assert_selector ".isp-keys", text: "switch chats", visible: true
  end

  test "down and up open the chat below and above" do
    visit conversation_path(@chats.first)
    press "ArrowDown"
    assert_current_path conversation_path(@chats.second)
    assert_selector "a.msg-row.is-active[aria-current='page']", text: /\bsplit_friend_1\b/
    press "ArrowUp"
    assert_current_path conversation_path(@chats.first)
  end

  test "plain arrows stay in the message box, Alt+arrows switch chats" do
    visit conversation_path(@chats.second)
    find("#new_message textarea").click
    execute_script("document.querySelector('#new_message textarea').dispatchEvent(new KeyboardEvent('keydown', { key: 'ArrowDown', bubbles: true }))")
    assert_current_path conversation_path(@chats.second)
    press "ArrowDown", alt: true
    assert_current_path conversation_path(@chats.third)
  end

  test "the list keeps its scroll when another chat opens" do
    visit conversation_path(@chats.first)
    execute_script("document.querySelector('#msg_rows').scrollTop = 300")
    find("a.msg-row", text: "split_friend_12").click
    assert_current_path conversation_path(@chats[12])
    assert_operator evaluate_script("document.querySelector('#msg_rows').scrollTop"), :>, 150
  end

  test "a half-written message waits for you in its chat" do
    visit conversation_path(@chats.first)
    find("#new_message textarea").fill_in(with: "Coffee next week?")
    find("a.msg-row", text: /\bsplit_friend_1\b/).click
    assert_current_path conversation_path(@chats.second)
    assert_equal "", find("#new_message textarea").value
    find("a.msg-row", text: /\bsplit_friend_0\b/).click
    assert_current_path conversation_path(@chats.first)
    assert_equal "Coffee next week?", find("#new_message textarea").value
  end

  test "a sent message is no longer kept as a draft" do
    visit conversation_path(@chats.first)
    find("#new_message textarea").fill_in(with: "See you Friday")
    find("#new_message textarea").send_keys(:enter)
    assert_selector ".msg-bubble, .msg-message", text: "See you Friday"
    visit conversation_path(@chats.first)
    assert_equal "", find("#new_message textarea").value
  end
end
