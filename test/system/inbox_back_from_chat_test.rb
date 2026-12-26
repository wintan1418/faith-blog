# frozen_string_literal: true

require "application_system_test_case"

# Back from a chat to the inbox on a phone: the list shows at once from
# Turbo's saved copy, where you left it, and catches up a moment later.
# The inbox used to opt out of the saved copy, so Back downloaded the whole
# list first with the chat still on screen, then swapped it in and jumped
# the scroll: the founder saw the list lag before it would scroll (Dec 2026).
class InboxBackFromChatTest < ApplicationSystemTestCase
  include Warden::Test::Helpers

  setup do
    seen = { welcomed_at: Time.current, seen_release_id: Announcement.maximum(:id).to_i,
             tour_completed_at: Time.current, onboarding_dismissed_at: Time.current }
    @me = create_member("back_me", **seen)
    @friends = 20.times.map do |i|
      friend = create_member("back_friend_#{i}", **seen)
      chat = Conversation.find_or_create_between!(@me, friend)
      Message.create!(conversation: chat, sender: friend, body: "Hello #{i}", created_at: (i + 1).minutes.ago)
      friend
    end
    login_as @me, scope: :user
    page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride", width: 390, height: 844, deviceScaleFactor: 2, mobile: true)
  end

  teardown do
    page.driver.browser.execute_cdp("Emulation.clearDeviceMetricsOverride") rescue nil
    Warden.test_reset!
  end

  test "Back shows the saved list without waiting for the server, then brings it up to date" do
    visit conversations_path
    assert_selector "#msg_rows .msg-row", count: 20
    execute_script(<<~JS)
      window.__inboxFetches = 0
      document.addEventListener("turbo:before-fetch-request", (e) => {
        if (e.detail.url.pathname === "/inbox") window.__inboxFetches++
      })
    JS

    find("#msg_rows .msg-row", text: "back_friend_5").click
    assert_current_path %r{\A/inbox/\d+\z}
    # Someone writes while you're in the chat.
    newcomer = create_member("back_newcomer", welcomed_at: Time.current)
    Message.create!(conversation: Conversation.find_or_create_between!(@me, newcomer), sender: newcomer, body: "Just arrived")

    page.go_back
    assert_current_path "/inbox"
    assert_selector "#msg_rows .msg-row", minimum: 20
    assert_equal 0, evaluate_script("window.__inboxFetches"), "Back waited on a fresh download of the inbox"

    # The saved list catches up on its own.
    assert_selector "#msg_rows > :first-child .msg-row", text: "back_newcomer", wait: 5
  end
end
