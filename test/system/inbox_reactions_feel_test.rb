# frozen_string_literal: true

require "application_system_test_case"

# How the chat's reactions feel (Dec 2026, founder report):
#   - the composer's emoji picker took over a second to show anything the
#     first time, so people thought it was broken;
#   - on a computer the hover bar snapped away the moment the mouse slipped
#     off the message;
#   - on a phone, long-pressing a message near the top put its menu below the
#     message, behind the next bubble (dark mode).
class InboxReactionsFeelTest < ApplicationSystemTestCase
  include Warden::Test::Helpers

  driven_by :selenium, using: :headless_chrome, screen_size: [ 1280, 900 ], options: { name: :reactions_feel_chrome }

  setup do
    seen = { welcomed_at: Time.current, seen_release_id: Announcement.maximum(:id).to_i,
             tour_completed_at: Time.current, onboarding_dismissed_at: Time.current }
    @me = create_member("feel_me", **seen)
    @friend = create_member("feel_friend", **seen)
    @chat = Conversation.find_or_create_between!(@me, @friend)
    @messages = 14.times.map do |i|
      Message.create!(conversation: @chat, sender: i.even? ? @friend : @me,
                      body: i == 1 ? "Nope" : "Message number #{i}", created_at: (30 - i).minutes.ago)
    end
    login_as @me, scope: :user
  end

  teardown do
    page.driver.browser.execute_cdp("Emulation.clearDeviceMetricsOverride") rescue nil
    page.driver.browser.execute_cdp("Emulation.setTouchEmulationEnabled", enabled: false) rescue nil
    page.execute_script("localStorage.removeItem('fc-dark')") rescue nil
    Warden.test_reset!
  end

  test "the chat composer's emoji picker opens with its emoji at once" do
    visit conversation_path(@chat)
    # Nothing is built on a plain visit (a hidden picker cost a render and a
    # data check on every chat); the emoji list is warmed while idle.
    assert_no_selector ".msg-compose emoji-picker", visible: :all
    sleep 3

    find(".msg-compose [data-action*='emoji-picker#toggle']").click
    picker = find(".msg-compose emoji-picker", visible: :all, wait: 5)
    assert_equal ReactionsHelper::EMOJI_DATA_PATH, picker["data-source"]
    shown_ms = evaluate_async_script(<<~JS)
      const done = arguments[0], start = performance.now()
      const tick = () => {
        const p = document.querySelector(".msg-compose emoji-picker")
        const emoji = p?.shadowRoot?.querySelectorAll(".emoji-menu:not(.favorites) button.emoji")[12]
        if (emoji && emoji.getBoundingClientRect().width > 0) return done(Math.round(performance.now() - start))
        if (performance.now() - start > 5000) return done(-1)
        requestAnimationFrame(tick)
      }
      tick()
    JS
    assert shown_ms >= 0, "the picker never showed its emoji"
    assert shown_ms < 300, "the picker took #{shown_ms}ms to show its emoji after the click"
  end

  test "computer: the hover bar stays a moment after the mouse leaves, then goes" do
    visit conversation_path(@chat)
    skip "this machine reports no hover" unless evaluate_script("matchMedia('(hover: hover) and (pointer: fine)').matches")

    item = "##{ActionView::RecordIdentifier.dom_id(@messages[6])}"
    find("#{item} .msg-body").hover
    assert_selector "#{item} .msg-actions", visible: true

    # Off the message, onto the chat header.
    find(".msg-thread-head").hover
    assert evaluate_script("getComputedStyle(document.querySelector('#{item} .msg-actions')).display === 'flex'"),
           "the bar disappeared the instant the mouse left"
    assert_no_selector "#{item} .msg-actions", visible: true, wait: 2

    # Another message takes over at once, the first one's bar closes.
    other = "##{ActionView::RecordIdentifier.dom_id(@messages[8])}"
    find("#{item} .msg-body").hover
    find("#{other} .msg-body").hover
    assert_selector "#{other} .msg-actions", visible: true
    assert_no_selector "#{item}.is-hovered"
  end

  test "phone: a long-pressed message's menu sits on top of every bubble" do
    page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride", width: 390, height: 844, deviceScaleFactor: 2, mobile: true)
    page.driver.browser.execute_cdp("Emulation.setTouchEmulationEnabled", enabled: true, maxTouchPoints: 5)
    visit conversation_path(@chat)
    page.execute_script("localStorage.setItem('fc-dark', '1')")
    visit conversation_path(@chat)
    assert_selector "html.theme-dark"
    assert_selector ".msg-item .msg-bubble", minimum: 10

    # The first message fully under the header: no room above, so the menu
    # opens below it, over the next bubble.
    box = evaluate_script(<<~JS)
      (() => {
        const head = document.querySelector(".msg-thread-head").getBoundingClientRect().bottom
        const b = [...document.querySelectorAll(".msg-item .msg-bubble")].find(e => e.getBoundingClientRect().top > head + 2)
        b.id ||= "feel-target"
        const r = b.getBoundingClientRect()
        return { id: b.id, x: r.left + Math.min(r.width / 2, 40), y: r.top + r.height / 2 }
      })()
    JS
    browser = page.driver.browser
    browser.execute_cdp("Input.dispatchTouchEvent", type: "touchStart", touchPoints: [ { x: box["x"], y: box["y"] } ])
    sleep 0.65
    browser.execute_cdp("Input.dispatchTouchEvent", type: "touchEnd", touchPoints: [])
    assert_selector ".msg-actions.is-open", visible: true

    covered = evaluate_script(<<~JS)
      (() => {
        const menu = document.querySelector(".msg-actions.is-open")
        const head = document.querySelector(".msg-thread-head").getBoundingClientRect()
        const composer = document.querySelector(".msg-composer").getBoundingClientRect()
        const m = menu.getBoundingClientRect()
        const buttons = [...menu.querySelectorAll("button, a")].filter(b => b.getBoundingClientRect().width > 0)
        const hidden = buttons.filter(b => {
          const r = b.getBoundingClientRect()
          const hit = document.elementFromPoint(r.left + r.width / 2, r.top + r.height / 2)
          return !menu.contains(hit)
        }).map(b => b.getAttribute("aria-label") || b.className)
        return { hidden, count: buttons.length, inside: m.top >= head.bottom && m.bottom <= composer.top }
      })()
    JS
    assert covered["count"] >= 3, "the menu has no visible buttons"
    assert_empty covered["hidden"], "menu buttons covered by another bubble"
    assert covered["inside"], "the menu spills under the header or the composer"
  end
end
