# frozen_string_literal: true

require "application_system_test_case"

# The unread badges change the moment something is read, on a phone:
#  - going back to a page Turbo saved earlier used to bring the old count back;
#  - opening the bell marked alerts read but left its number up;
#  - a message arriving in an open chat raised the count while it was being read.
# And the phone menu keeps profile and Log out at the bottom, in view.
class BadgeCountsTest < ApplicationSystemTestCase
  include Warden::Test::Helpers

  driven_by :selenium, using: :headless_chrome, screen_size: [ 390, 844 ], options: { name: :phone_badge_counts }

  INBOX_BADGE = ".fc-nav-inbox .fc-count-badge"
  BELL_BADGE = ".fc-nav-notifications .fc-count-badge"

  setup do
    ENV["AI_MODERATION_STUB"] = "1"
    seen = { welcomed_at: Time.current, seen_release_id: Announcement.maximum(:id).to_i,
             tour_completed_at: Time.current, onboarding_dismissed_at: Time.current }
    @me = create_member("badge_me", **seen)
    @friend = create_member("badge_friend", **seen)
    @chat = Conversation.find_or_create_between!(@me, @friend)
    Message.create!(conversation: @chat, sender: @friend, body: "Hello brother")
    Notification.where(user: @me).delete_all
    login_as @me, scope: :user
  end

  teardown { Warden.test_reset! }

  test "after reading a chat, going back to an earlier page does not bring the old count back" do
    visit rooms_path
    assert_selector INBOX_BADGE, text: "1"

    find(".fc-nav-inbox").click
    assert_selector "#msg_rows .msg-row"
    find("#msg_rows .msg-row", match: :first).click
    assert_selector "#messages", text: "Hello brother"
    assert_no_selector INBOX_BADGE

    page.go_back
    assert_selector "#msg_rows .msg-row"
    page.go_back
    assert_current_path rooms_path
    assert_no_selector INBOX_BADGE
    # The label is set as the page connects; wait for it rather than read the
    # instant after Back.
    assert_selector ".fc-nav-inbox[aria-label='Messages']"
    assert_no_selector ".fc-nav-inbox[aria-label^='Messages,']"
  end

  test "opening the bell clears its count at once, and it stays cleared on a saved page" do
    Notification.create!(user: @me, actor: @friend, notifiable: @friend, notification_type: :new_follower)
    visit rooms_path
    assert_selector BELL_BADGE, text: "1"

    find(".fc-nav-notifications").click
    assert_no_selector BELL_BADGE
    assert_selector ".fc-notif-dialog[open] .fc-notif-row"
    page.execute_script("document.querySelector('.fc-notif-dialog').close()")

    find(".fc-nav-inbox").click
    assert_selector "#msg_rows .msg-row"
    assert_no_selector BELL_BADGE
    page.go_back
    assert_current_path rooms_path
    assert_no_selector BELL_BADGE
  end

  test "tapping an unread chat clears its row and the counts as it is tapped" do
    visit conversations_path
    assert_selector INBOX_BADGE, text: "1"
    assert_selector "#msg_rows .msg-row.is-unread .msg-row-unread", text: "1"
    assert_selector ".msg-filter-count", text: "1"

    # Stop the tap from leaving the page, so what it changed here can be seen.
    page.execute_script("document.addEventListener('turbo:click', (e) => e.preventDefault(), { once: true }); window.addEventListener('click', (e) => e.preventDefault(), { once: true })")
    find("#msg_rows .msg-row", match: :first).click

    assert_no_selector INBOX_BADGE
    assert_no_selector "#msg_rows .msg-row.is-unread"
    assert_no_selector ".msg-row-unread"
    assert_no_selector ".msg-filter-count"
  end

  test "opening one alert lowers the bell's count as it is tapped" do
    2.times { Notification.create!(user: @me, actor: @friend, notifiable: @friend, notification_type: :new_follower) }
    visit notifications_path
    assert_selector BELL_BADGE, text: "2"
    assert_selector ".alr-row.is-unread", count: 2

    # Stop the tap from leaving the page, so what it changed here can be seen.
    page.execute_script("document.addEventListener('turbo:click', (e) => e.preventDefault(), { once: true }); document.querySelector('.alr-link').addEventListener('click', (e) => e.preventDefault())")
    find(".alr-link", match: :first).click

    assert_selector BELL_BADGE, text: "1"
    assert_selector ".alr-row.is-unread", count: 1
  end

  test "a message that arrives while its chat is open is read, so the count does not go up" do
    visit conversation_path(@chat)
    assert_selector "#messages", text: "Hello brother"
    assert_no_selector INBOX_BADGE

    Message.create!(conversation: @chat, sender: @friend, body: "Are you there?")
    assert_equal 1, User.find(@me.id).unread_conversations_count
    page.execute_script("window.dispatchEvent(new Event('focus'))") # the chat's catch-up fetches it

    assert_selector "#messages", text: "Are you there?"
    assert_no_selector INBOX_BADGE
    Timeout.timeout(5) { sleep 0.1 until User.find(@me.id).unread_conversations_count.zero? }
  end

  test "the phone menu is a side panel with profile and Log out at the bottom, above the bottom nav" do
    visit rooms_path
    find(".eg-me").click
    assert_selector ".sdm-menu .sdm-foot", text: "Log out"

    sleep 0.4 # the panel slides in
    box = page.evaluate_script(<<~JS)
      (() => {
        const rect = (sel) => { const r = document.querySelector(sel).getBoundingClientRect(); return { top: r.top, bottom: r.bottom, left: r.left, right: r.right } }
        const scroll = document.querySelector(".sdm-scroll")
        return { menu: rect(".sdm-menu"), foot: rect(".sdm-foot"), out: rect(".sdm-foot button"), me: rect(".sdm-foot .sdm-me"),
                 nav: rect(".fc-bottom-nav"), width: document.documentElement.clientWidth, scrolls: scroll.scrollHeight > scroll.clientHeight,
                 line: getComputedStyle(document.querySelector(".sdm-foot")).borderTopWidth }
      })()
    JS
    assert_in_delta box["width"], box["menu"]["right"], 1, "the panel sits against the right edge"
    assert_operator box["menu"]["left"], :>, 40, "some of the page still shows beside it"
    assert_operator box["out"]["bottom"], :<=, box["nav"]["top"], "Log out is above the bottom nav"
    assert_operator box["me"]["bottom"], :<=, box["out"]["top"] + 1, "profile, then Log out"
    assert_operator box["foot"]["bottom"], :<=, box["menu"]["bottom"]
    assert box["scrolls"], "the links above scroll; the bottom two stay put"
    assert_equal "1px", box["line"]

    find(".sdm-foot .sdm-me").click
    assert_current_path user_path(@me.username)
  end
end
