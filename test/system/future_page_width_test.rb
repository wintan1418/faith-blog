# frozen_string_literal: true

require "application_system_test_case"

# Brethreign Tomorrow (/future) fits a phone with no sideways scroll, the
# chapters reveal as they scroll in, and with reduced motion everything is
# shown straight away. FUTURE_SHOTS_DIR saves screenshots for design review.
class FuturePageWidthTest < ApplicationSystemTestCase
  SHOTS = ENV["FUTURE_SHOTS_DIR"]
  CHAPTERS = %w[languages calls reels rooms podcasts events jobs mentor live].freeze

  def size!(width, height, mobile: true)
    page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride", width: width, height: height, deviceScaleFactor: 2, mobile: mobile)
  end

  def fits!(width)
    assert_operator page.evaluate_script("document.documentElement.scrollWidth"), :<=, width + 1
  end

  def shot(name, selector = nil)
    return if SHOTS.blank?
    page.execute_script("document.querySelector(arguments[0]).scrollIntoView({behavior: 'instant', block: 'start'})", selector) if selector
    sleep 1.4
    page.save_screenshot(File.join(SHOTS, "#{name}.png"))
  end

  def scroll_through!
    page.execute_script(<<~JS)
      window.__ftDone = false;
      (async () => {
        const step = Math.round(window.innerHeight * 0.6);
        for (let y = 0; y <= document.body.scrollHeight; y += step) {
          window.scrollTo({ top: y, behavior: "instant" });
          // Two frames: intersection is measured when a frame renders, and on a
          // busy machine a 60ms step could pass a chapter between two frames.
          await new Promise(r => requestAnimationFrame(() => requestAnimationFrame(r)));
          await new Promise(r => setTimeout(r, 60));
        }
        window.__ftDone = true;
      })();
    JS
    Timeout.timeout(20) { sleep 0.2 until page.evaluate_script("window.__ftDone") }
  end

  teardown do
    page.driver.browser.execute_cdp("Emulation.setEmulatedMedia", features: []) rescue nil
    page.driver.browser.execute_cdp("Emulation.clearDeviceMetricsOverride") rescue nil
  end

  test "the tour fits a 390px phone, reveals as you scroll and ends with Give" do
    size!(390, 844)
    visit future_path
    assert_selector "h1", text: /Brethreign\s+Tomorrow/
    fits!(390)
    shot("phone-01-hero")

    scroll_through!
    fits!(390)
    # Every chapter is revealed after scrolling through.
    assert_no_selector ".ft [data-reveal]:not(.is-in)", visible: :all
    assert_selector "[data-testid=future-give][href^='/donation']"
    # The sticky chapter bar follows the chapters, and the language card cycles.
    page.execute_script("document.querySelector('#languages').scrollIntoView({behavior: 'instant', block: 'center'})")
    sleep 3.2
    refute_equal "Grateful for this community.", page.evaluate_script("document.querySelector('[data-translate-text]').textContent")
    assert_selector ".ft-prog-dot.is-active[href='#languages']"

    shot("phone-02-already", "#already")
    shot("phone-03-ladder", "#ladder")
    CHAPTERS.each_with_index { |id, i| shot("phone-#{format('%02d', i + 4)}-#{id}", "##{id}") }
    shot("phone-13-more", ".ft-more")
    shot("phone-14-build", "#build")
  end

  test "with reduced motion every chapter is visible without scrolling" do
    size!(390, 844)
    page.driver.browser.execute_cdp("Emulation.setEmulatedMedia", features: [ { name: "prefers-reduced-motion", value: "reduce" } ])
    visit future_path
    assert_selector "h1", text: /Brethreign\s+Tomorrow/
    opacity = page.evaluate_script("getComputedStyle(document.querySelector('#build [data-reveal]')).opacity")
    assert_equal "1", opacity
    assert_equal "1", page.evaluate_script("getComputedStyle(document.querySelector('#calls .ft-stage')).opacity")
    # The language card doesn't cycle with reduced motion.
    sleep 3
    assert_equal "Grateful for this community.", page.evaluate_script("document.querySelector('[data-translate-text]').textContent")
    fits!(390)
  end

  test "desktop and tablet layouts" do
    size!(1440, 900, mobile: false)
    visit future_path
    assert_selector "h1", text: /Brethreign\s+Tomorrow/
    fits!(1440)
    shot("desk-01-hero")
    scroll_through!
    shot("desk-02-already", "#already")
    shot("desk-03-ladder", "#ladder")
    CHAPTERS.each_with_index { |id, i| shot("desk-#{format('%02d', i + 4)}-#{id}", "##{id}") }
    shot("desk-13-more", ".ft-more")
    shot("desk-14-build", "#build")

    size!(820, 1180)
    visit future_path
    fits!(820)
    shot("tablet-1-hero")
  end
end
