# frozen_string_literal: true

require "application_system_test_case"

# The inbox search box narrows the list as you type (inbox_search_controller.js),
# keeps the caret where it was, and Escape or the clear button brings the
# whole list back.
class InboxLiveSearchSystemTest < ApplicationSystemTestCase
  include Warden::Test::Helpers

  driven_by :selenium, using: :headless_chrome, screen_size: [ 1280, 820 ]

  setup do
    seen = { welcomed_at: Time.current, seen_release_id: Announcement.maximum(:id).to_i,
             tour_completed_at: Time.current, onboarding_dismissed_at: Time.current }
    @me = create_member("live_search_me", **seen)
    { "grace_sings" => "See you at the prayer meeting", "peter_fisher" => "The boat is ready",
      "martha_hosts" => "Dinner after service" }.each_with_index do |(name, body), i|
      friend = create_member(name, **seen)
      chat = Conversation.find_or_create_between!(@me, friend)
      Message.create!(conversation: chat, sender: friend, body: body, created_at: i.minutes.ago)
    end
    login_as @me, scope: :user
  end

  teardown { Warden.test_reset! }

  def box = find(".msg-search input[name='q']")

  test "typing narrows the list, and clearing brings it back" do
    visit conversations_path
    assert_selector "#msg_rows a.msg-row", count: 3

    box.click
    box.send_keys "pet"
    assert_current_path conversations_path(q: "pet")
    assert_selector "#msg_rows a.msg-row", count: 1, text: "peter_fisher"
    # Still typing in the box, caret at the end.
    assert_equal "q", evaluate_script("document.activeElement.name")
    assert_equal 3, evaluate_script("document.activeElement.selectionStart")

    box.send_keys [ :backspace ] * 3, "prayer"
    assert_selector "#msg_rows a.msg-row", count: 1, text: "grace_sings"
    assert_selector "#msg_rows .msg-row-preview mark", text: "prayer"

    box.send_keys "zzz"
    assert_selector "[data-testid='inbox-search-empty']", text: 'No chats match "prayerzzz"'

    box.send_keys :escape
    assert_current_path conversations_path
    assert_selector "#msg_rows a.msg-row", count: 3
    assert_equal "", box.value

    box.send_keys "mar"
    assert_selector "#msg_rows a.msg-row", count: 1, text: "martha_hosts"
    find(".isr-clear").click
    assert_selector "#msg_rows a.msg-row", count: 3
    assert_no_selector ".isr-clear", visible: true
  end

  test "typing never adds a history entry per key, and refresh keeps the search" do
    visit conversations_path
    length = evaluate_script("history.length")
    box.click
    box.send_keys "g"
    assert_selector "#msg_rows a.msg-row", count: 1
    box.send_keys "race"
    assert_current_path conversations_path(q: "grace")
    assert_selector "#msg_rows a.msg-row", count: 1, text: "grace_sings"
    assert_equal length, evaluate_script("history.length")

    refresh
    assert_equal "grace", box.value
    assert_selector "#msg_rows a.msg-row", count: 1, text: "grace_sings"
  end

  test "Alt+arrows still switch chats from the search box, within the results" do
    visit conversations_path
    box.click
    execute_script(ALT_DOWN)
    assert_current_path %r{\A/inbox/\d+\z}
    assert_selector "a.msg-row.is-active", text: "peter_fisher"

    box.click
    box.send_keys "ma"
    assert_current_path %r{q=ma}
    assert_selector "#msg_rows a.msg-row", count: 1, text: "martha_hosts"
    execute_script(ALT_DOWN)
    assert_current_path %r{\A/inbox/\d+\?q=ma\z}
    assert_selector "a.msg-row.is-active", text: "martha_hosts"
    assert_selector "#msg_rows a.msg-row", count: 1 # the list beside the chat stays narrowed
    assert_equal "ma", box.value
  end

  ALT_DOWN = "document.querySelector('.msg-search input').dispatchEvent(" \
             "new KeyboardEvent('keydown', { key: 'ArrowDown', altKey: true, bubbles: true }))"
end
