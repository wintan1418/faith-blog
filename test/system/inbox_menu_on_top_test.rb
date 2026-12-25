# frozen_string_literal: true

require "application_system_test_case"

# Every message's menu, and the quick-reaction pill, must sit on top of the
# chat: in light and dark, beside photos, near the top and bottom of the chat.
# Members kept finding the menu behind the next bubble or picture after the
# first fix only covered one text message in dark mode (Dec 2026).
class InboxMenuOnTopTest < ApplicationSystemTestCase
  include Warden::Test::Helpers

  PHOTO = Rails.root.join("test/fixtures/files/status-photo.jpg")

  setup do
    seen = { welcomed_at: Time.current, seen_release_id: Announcement.maximum(:id).to_i,
             tour_completed_at: Time.current, onboarding_dismissed_at: Time.current }
    @me = create_member("ontop_me", **seen)
    @friend = create_member("ontop_friend", **seen)
    @chat = Conversation.find_or_create_between!(@me, @friend)
    12.times do |i|
      m = Message.new(conversation: @chat, sender: i.even? ? @friend : @me,
                      body: [ "Nope", "Here is the flyer", "A longer message that wraps over a few lines on a phone screen" ][i % 3],
                      created_at: (30 - i).minutes.ago)
      m.images.attach(io: File.open(PHOTO), filename: "p#{i}.jpg", content_type: "image/jpeg") if i % 3 == 1
      m.save!
    end
    login_as @me, scope: :user
    browser = page.driver.browser
    browser.execute_cdp("Emulation.setDeviceMetricsOverride", width: 390, height: 844, deviceScaleFactor: 2, mobile: true)
    browser.execute_cdp("Emulation.setTouchEmulationEnabled", enabled: true, maxTouchPoints: 5)
  end

  teardown do
    page.driver.browser.execute_cdp("Emulation.clearDeviceMetricsOverride") rescue nil
    page.driver.browser.execute_cdp("Emulation.setTouchEmulationEnabled", enabled: false) rescue nil
    page.execute_script("localStorage.removeItem('fc-dark')") rescue nil
    Warden.test_reset!
  end

  HIDDEN_IN = <<~JS
    window.__hiddenIn = (box) => [...box.querySelectorAll("button, a")].filter(b => b.getBoundingClientRect().width > 0).filter(b => {
      const r = b.getBoundingClientRect()
      const hit = document.elementFromPoint(r.left + r.width / 2, r.top + r.height / 2)
      return !box.contains(hit)
    }).length
  JS

  # Opens each message's menu (and its reaction pill) in turn, at the top and
  # the bottom of the chat, and lists every one something else paints over.
  def covered_buttons
    execute_script(HIDDEN_IN)
    count = evaluate_script("document.querySelectorAll('.msg-item').length")
    bad = []
    count.times do |i|
      %w[start end].each do |edge|
        execute_script(<<~JS, i, edge)
          const item = document.querySelectorAll(".msg-item")[arguments[0]]
          item.scrollIntoView({ block: arguments[1] })
        JS
        sleep 0.1
        result = evaluate_script(<<~JS, i)
          (() => {
            const item = document.querySelectorAll(".msg-item")[arguments[0]]
            const el = item.querySelector("[data-controller~='message-menu']")
            const menu = el && window.Stimulus.getControllerForElementAndIdentifier(el, "message-menu")
            if (!menu?.hasActionsTarget) return null
            // A finger that just tapped the next message (a photo, Reply)
            // leaves focus there, as it does on a phone.
            const next = document.querySelectorAll(".msg-item")[arguments[0] + 1]
            next?.querySelector("a[href], button")?.focus({ preventScroll: true })
            menu.open()
            return { photo: !!item.querySelector(".msg-image"), menu: window.__hiddenIn(menu.actionsTarget) }
          })()
        JS
        next unless result
        sleep 0.15
        where = "##{i} at #{edge}#{' (photo)' if result['photo']}"
        menu_hidden = evaluate_script("window.__hiddenIn(document.querySelector('.msg-actions.is-open'))")
        bad << "menu #{where}: #{menu_hidden} covered" if menu_hidden.positive?
        execute_script("document.querySelector('.msg-actions.is-open .msg-action--react')?.click()")
        sleep 0.25
        pill_hidden = evaluate_script(<<~JS)
          (() => { const p = document.querySelector(".msg-react-pill:not([hidden])"); return p ? window.__hiddenIn(p) : 0 })()
        JS
        bad << "pill #{where}: #{pill_hidden} covered" if pill_hidden.positive?
        execute_script(<<~JS, i)
          const el = document.querySelectorAll(".msg-item")[arguments[0]].querySelector("[data-controller~='message-menu']")
          window.Stimulus.getControllerForElementAndIdentifier(el, "message-menu").close()
        JS
        sleep 0.05
      end
    end
    bad
  end

  test "every menu and reaction pill is on top, light and dark" do
    visit conversation_path(@chat)
    assert_selector ".msg-item .msg-image", minimum: 3
    assert_empty covered_buttons, "light mode"

    page.execute_script("localStorage.setItem('fc-dark', '1')")
    visit conversation_path(@chat)
    assert_selector "html.theme-dark"
    assert_selector ".msg-item .msg-image", minimum: 3
    assert_empty covered_buttons, "dark mode"
  end
end
