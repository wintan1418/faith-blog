# frozen_string_literal: true

require "application_system_test_case"

# Calm Glass: on a phone the feed only moves with the reader's finger (no
# cards trailing behind or photos drifting), and the glass bar stays whole
# while scrolling. Lively motion (a setting) brings the splitting bar back.
class CalmGlassTest < ApplicationSystemTestCase
  include Warden::Test::Helpers
  setup do
    ENV["AI_MODERATION_STUB"] = "1"
    seen = { welcomed_at: Time.current, seen_release_id: Announcement.maximum(:id).to_i,
             tour_completed_at: Time.current, onboarding_dismissed_at: Time.current }
    @me = create_member("calm_me", **seen)
    ada = create_member("calm_ada", **seen)
    12.times do |i|
      Post.create!(user: ada, title: "Breath #{i}", content: "A quiet word number #{i}. " * 12, status: :published,
                   moderation_status: :approved, published_at: (i + 1).minutes.ago)
    end
    login_as @me, scope: :user
    browser = page.driver.browser
    browser.execute_cdp("Emulation.setDeviceMetricsOverride", width: 390, height: 844, deviceScaleFactor: 2, mobile: true)
    browser.execute_cdp("Emulation.setTouchEmulationEnabled", enabled: true)
  end

  teardown do
    browser = page.driver.browser
    browser.execute_cdp("Emulation.setTouchEmulationEnabled", enabled: false)
    browser.execute_cdp("Emulation.clearDeviceMetricsOverride")
    Warden.test_reset!
  end

  # Scrolls down in steps, reporting whether any card was moved off its place
  # mid-scroll and whether the bar split.
  def scroll_and_watch
    page.evaluate_async_script(<<~JS)
      const done = arguments[0]
      const shifted = () => [...document.querySelectorAll(".eg-stream > *")].some(c => c.style.translate || c.style.transform)
      let moved = false
      ;(async () => {
        for (let y = 100; y <= 1500; y += 100) {
          window.scrollTo(0, y)
          await new Promise(r => requestAnimationFrame(() => requestAnimationFrame(r)))
          moved = moved || shifted()
        }
        await new Promise(r => setTimeout(r, 300))
        done({ moved, compact: document.querySelector(".lg-dock").classList.contains("is-compact") })
      })()
    JS
  end

  test "calm by default: cards never trail the scroll and the bar stays whole" do
    visit feed_path
    assert_selector ".eg-stream > *", minimum: 8
    result = scroll_and_watch
    assert_equal false, result["moved"], "a card moved off its place while scrolling"
    assert_equal false, result["compact"], "the bar split while scrolling"
    label = page.evaluate_script("getComputedStyle(document.querySelector('.lg-dock .fc-bottom-nav-item > span')).fontSize")
    assert_equal "11.5px", label, "tabs show their words, big enough to read"
  end

  # The bar measures itself once the page is laid out (not while Turbo swaps
  # it in), and only then places the drop: it must still land on the open tab.
  test "the drop sits on the open tab once the page is shown" do
    visit feed_path
    assert_selector ".lg-lens.is-placed", visible: :all
    gap = page.evaluate_script(<<~'JS')
      (() => {
        const lens = document.querySelector(".lg-lens")
        const tab = document.querySelector("nav.lg-dock .fc-bottom-nav-item.is-active")
        const left = parseFloat(/translate3d\(([-\d.]+)px/.exec(lens.style.transform)[1])
        return Math.abs(left + parseFloat(lens.style.width) / 2 - (tab.offsetLeft + tab.offsetWidth / 2))
      })()
    JS
    assert_operator gap, :<, 2, "the drop is off the Feed tab by #{gap}px"
  end

  test "Lively motion brings back the bar that splits on scroll" do
    @me.update!(lively_motion: true)
    visit feed_path
    assert_selector "html.motion-lively", visible: :all
    assert_equal true, scroll_and_watch["compact"]
  end
end
