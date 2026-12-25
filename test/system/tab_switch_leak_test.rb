# frozen_string_literal: true

require "application_system_test_case"

# "When you switch tabs from inbox to feed and back it hangs, and more and
# more." Turbo keeps one JavaScript page alive across visits, so anything a
# page starts (a polling timer, a listener on window/document) and never
# stops piles up with every switch. This drives Feed ↔ Inbox like a member
# in the Android app and checks that live timers, global listeners and
# background requests stay flat instead of growing per switch.
class TabSwitchLeakTest < ApplicationSystemTestCase
  include Warden::Test::Helpers

  # The phone website (the apps hide the web nav and use native tabs, where
  # each tab is its own page: see the "comes back into view" test).
  PHONE_USER_AGENT = "Mozilla/5.0 (Linux; Android 16; Pixel 9) AppleWebKit/537.36 (KHTML, like Gecko) " \
                     "Chrome/133.0.0.0 Mobile Safari/537.36"

  driven_by :selenium, using: :headless_chrome, screen_size: [ 412, 900 ], options: { name: :phone_tab_switch } do |options|
    options.add_argument("--user-agent=#{PHONE_USER_AGENT}")
  end

  # Counts live intervals, pending timeouts, listeners added to window and
  # document (minus removed ones) and every fetch. Installed before any page
  # script runs, and it survives Turbo visits (same JS realm).
  PROBE = <<~JS
    (() => {
      const p = window.__probe = { intervals: new Set(), timeouts: new Set(), listeners: 0, fetches: [] }
      const si = window.setInterval, ci = window.clearInterval, st = window.setTimeout, ct = window.clearTimeout
      window.setInterval = function (...a) { const id = si.apply(this, a); p.intervals.add(id); return id }
      window.clearInterval = function (id) { p.intervals.delete(id); return ci.call(this, id) }
      window.setTimeout = function (fn, ms, ...rest) {
        let id
        const wrapped = typeof fn === "function" ? function (...x) { p.timeouts.delete(id); return fn.apply(this, x) } : fn
        id = st.call(this, wrapped, ms, ...rest); if (ms >= 1000) p.timeouts.add(id); return id
      }
      window.clearTimeout = function (id) { p.timeouts.delete(id); return ct.call(this, id) }
      for (const target of [ window, document ]) {
        const add = target.addEventListener, remove = target.removeEventListener
        target.addEventListener = function (...a) { p.listeners++; return add.apply(this, a) }
        target.removeEventListener = function (...a) { p.listeners--; return remove.apply(this, a) }
      }
      const f = window.fetch
      window.fetch = function (input, ...rest) {
        p.fetches.push({ url: String(input?.url || input).replace(location.origin, "").split("?")[0], at: performance.now() })
        return f.call(this, input, ...rest)
      }
    })()
  JS

  setup do
    seen = { welcomed_at: Time.current, seen_release_id: Announcement.maximum(:id).to_i,
             tour_completed_at: Time.current, onboarding_dismissed_at: Time.current }
    @me = create_member("tab_me", **seen)
    friend = create_member("tab_friend", **seen)
    chat = Conversation.find_or_create_between!(@me, friend)
    Message.create!(conversation: chat, sender: friend, body: "Hello brother")
    room = Room.create!(name: "Tab Switch Room", description: "x", room_type: :general, is_public: true)
    6.times { |i| Post.create!(user: friend, room: room, title: "Breath #{i + 1}", content: "A breath about work and life, with enough words to look real.", status: :published) }
    login_as @me, scope: :user
    page.driver.browser.execute_cdp("Page.addScriptToEvaluateOnNewDocument", source: PROBE)
  end

  teardown { Warden.test_reset! }

  def snapshot
    page.evaluate_script(<<~JS)
      ({ intervals: window.__probe.intervals.size, timeouts: window.__probe.timeouts.size,
         listeners: window.__probe.listeners, fetches: window.__probe.fetches.length })
    JS
  end

  def switch_to_inbox
    find("a.fc-nav-inbox", match: :first, visible: true).click
    assert_current_path "/inbox", wait: 10
    assert_text "tab_friend", wait: 10
  end

  def switch_to_feed
    find("a[href='/feed']:not([hidden])", match: :first, visible: true).click
    assert_current_path "/feed", wait: 10
    assert_selector "[data-impression-id]", minimum: 1, wait: 10
  end

  test "switching Feed and Inbox ten times doesn't pile up timers, listeners or background requests" do
    visit feed_path
    assert_selector "[data-impression-id]", minimum: 1, wait: 10
    switch_to_inbox
    switch_to_feed
    sleep 1
    base = snapshot

    10.times do
      switch_to_inbox
      switch_to_feed
    end
    sleep 1
    after = snapshot

    # Background requests made while sitting still for 8 seconds after the
    # switches (polls, pings). A leak multiplies these per switch.
    before_idle = page.evaluate_script("window.__probe.fetches.length")
    sleep 8
    idle = page.evaluate_script("window.__probe.fetches.slice(#{before_idle}).map(f => f.url)")

    per_switch = page.evaluate_script("window.__probe.fetches.slice(#{base['fetches']}, #{after['fetches']}).map(f => f.url)")
    if ENV["PROBE_VERBOSE"]
      puts "\n[tab-switch] base=#{base} after_10_switches=#{after} idle_8s_requests=#{idle.tally}"
      puts "[tab-switch] requests during 10 round trips: #{per_switch.tally.sort_by { -_2 }.to_h}"
    end

    assert_operator after["intervals"], :<=, base["intervals"] + 1, "live intervals grew: #{base} → #{after}"
    assert_operator after["timeouts"], :<=, base["timeouts"] + 3, "pending timers grew: #{base} → #{after}"
    assert_operator after["listeners"], :<=, base["listeners"] + 3, "window/document listeners grew: #{base} → #{after}"
    # Every breath and message used to carry a live emoji picker, and each one
    # re-checked the emoji database on the CDN on every visit (~20 requests a
    # switch). Pickers are now built only when opened.
    # The emoji list is warmed once per app session on chat pages, so the
    # composer's picker opens instantly; never once per page.
    assert_operator per_switch.grep(/emoji/).size, :<=, 1, "pages fetched emoji data without anyone opening a picker: #{per_switch.grep(/emoji/).size}"
    # Roughly the two pages plus the new-posts check; nothing per breath.
    assert_operator per_switch.size, :<=, 10 * 4, "too many requests per switch: #{per_switch.tally}"
    idle.tally.each do |url, count|
      assert_operator count, :<=, 2, "#{url} was requested #{count} times in 8 idle seconds: a poll is stacking up"
    end
  end
end
