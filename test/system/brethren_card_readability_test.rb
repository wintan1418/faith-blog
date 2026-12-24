# frozen_string_literal: true

require "application_system_test_case"

# The Brethren Card as people use it: the name and headline keep the
# palette's contrast-checked ink in both themes on every layout (the theme
# layers used to repaint them), turning the card over, the full-screen QR,
# and the owner picking a palette and layout.
class BrethrenCardReadabilityTest < ApplicationSystemTestCase
  include Warden::Test::Helpers

  setup do
    @me = create_member("card_reader", welcomed_at: Time.current, tour_completed_at: Time.current, onboarding_dismissed_at: Time.current)
    @me.profile.update!(headline: "Product designer", assembly: "Grace Chapel")
    login_as @me, scope: :user
  end

  teardown { Warden.test_reset! }

  def theme!(dark)
    page.execute_script("for (const el of [document.documentElement, document.body]) { el.classList.toggle('theme-dark', #{dark}); el.classList.toggle('theme-light', #{!dark}) }")
  end

  def inks
    page.evaluate_script(<<~JS)
      (() => {
        const front = document.querySelector(".bc-face--front")
        const css = getComputedStyle(front)
        const probe = (v) => { const s = document.createElement("span"); s.style.color = css.getPropertyValue(v); front.appendChild(s); const c = getComputedStyle(s).color; s.remove(); return c }
        const color = (sel) => { const el = front.querySelector(sel); return el ? getComputedStyle(el).color : null }
        return { name: color(".bc-name"), head: color(".bc-head"), k: probe("--k"), km: probe("--km"), l: probe("--l") }
      })()
    JS
  end

  test "name and headline keep the palette's ink in light and dark, on every layout" do
    Profile::CARD_LAYOUTS.each_key do |layout|
      %w[evergreen ocean silver desert].each do |palette|
        @me.profile.update!(card_layout: layout, card_style: palette)
        # The theme is a class on the page, so one visit covers both
        # (32 page loads made this test slow enough to time out on CI).
        visit card_path(@me.username)
        [ false, true ].each do |dark|
          theme!(dark)
          ink = inks
          where = "#{layout}/#{palette}/#{dark ? 'dark' : 'light'}"
          # Every layout, the wallet pass included, puts the name on the light end.
          assert_equal ink["k"], ink["name"], "#{where}: name"
          assert_equal ink["km"], ink["head"], "#{where}: headline" unless layout == "pass"
        end
      end
    end
  end

  test "turn the card over, open the QR full screen, and change the design" do
    page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride", width: 390, height: 844, deviceScaleFactor: 1, mobile: true)
    visit card_path(@me.username)
    assert_selector ".bc-face--back[aria-hidden=true]", visible: :all
    click_on "Turn over"
    assert_selector ".bc-flip.is-flipped"
    assert_selector ".bc-face--back[aria-hidden=false]", visible: :all
    assert_selector ".bc-face--back", text: "Grace Chapel"

    click_on "Show my QR"
    assert_selector ".bc-qr-sheet[open] .card-qr-box svg"
    width = page.evaluate_script("document.querySelector('.bc-qr-sheet .card-qr-box svg').getBoundingClientRect().width")
    assert_operator width, :>=, 250
    click_on "Done"
    assert_no_selector ".bc-qr-sheet[open]"

    find(".bc-swatch[aria-label='Deep ocean']").click
    assert_selector ".bc-stage.bc--ocean"
    find(".bc-lopt", text: "Glass badge").click
    assert_selector ".bc-stage--badge .bc-face--front.bc-badge"
    assert_equal %w[ocean badge], @me.profile.reload.then { |p| [ p.card_style, p.card_layout ] }

    find(".bc-toggle").click
    assert_selector ".bc-toggle[aria-pressed=false]"
    assert_no_selector ".bc-stage", text: "Grace Chapel", visible: :all
    assert_selector "a.card-act[href$='.vcf']", text: "Save contact"
    wide = page.evaluate_script("[...document.querySelectorAll('body *')].filter(e => e.getBoundingClientRect().right > innerWidth + 1).map(e => e.tagName + '.' + String(e.className.baseVal ?? e.className).slice(0, 40)).slice(0, 6)")
    assert_equal 0, page.evaluate_script("document.documentElement.scrollWidth - window.innerWidth"), "wider than the phone: #{wide.inspect}"
  ensure
    page.driver.browser.execute_cdp("Emulation.clearDeviceMetricsOverride")
  end

  # CARD_SHOTS=1: screenshots of every layout, front and back, phone and
  # desktop, light and dark, into tmp/card_shots/.
  test "screenshots" do
    skip unless ENV["CARD_SHOTS"]

    dir = Rails.root.join("tmp/card_shots")
    FileUtils.mkdir_p(dir)
    { "phone" => [ 390, 844, true ], "desktop" => [ 1280, 900, false ] }.each do |device, (w, h, mobile)|
      page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride", width: w, height: h, deviceScaleFactor: 1, mobile: mobile)
      Profile::CARD_LAYOUTS.each_key.with_index do |layout, i|
        @me.profile.update!(card_layout: layout, card_style: CardPalette::IDS[i * 3 % 11])
        # The theme is a class on the page, so one visit covers both
        # (32 page loads made this test slow enough to time out on CI).
        visit card_path(@me.username)
        [ false, true ].each do |dark|
          theme!(dark)
          sleep 0.3
          page.save_screenshot(dir.join("#{device}-#{layout}-#{dark ? 'dark' : 'light'}-front.png"))
          click_on "Turn over"
          sleep 0.8
          page.save_screenshot(dir.join("#{device}-#{layout}-#{dark ? 'dark' : 'light'}-back.png"))
        end
      end
    end
    page.driver.browser.execute_cdp("Emulation.clearDeviceMetricsOverride")
  end
end
