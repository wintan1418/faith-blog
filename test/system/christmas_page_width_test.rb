# frozen_string_literal: true

require "application_system_test_case"

# /christmas on a 390px phone: no sideways scroll, the song loads only on tap,
# and the picture card opens in the share sheet without leaving the page.
class ChristmasPageWidthTest < ApplicationSystemTestCase
  include Warden::Test::Helpers

  SHOTS = ENV["CHRISTMAS_SHOTS"]

  teardown { Warden.test_reset! }

  def phone!
    page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride", width: 390, height: 844, deviceScaleFactor: 2, mobile: true)
  end

  def shot(name)
    return unless SHOTS

    sleep 0.6
    page.save_screenshot(File.join(SHOTS, "#{name}.png"))
  end

  test "a carol day fits a phone and the card opens without navigating" do
    travel_to(Time.utc(2026, 12, 9, 9)) do
      phone!
      visit christmas_path
      assert_selector "[data-testid=christmas-today]"
      assert_equal 390, page.evaluate_script("document.documentElement.scrollWidth")
      assert_no_selector "iframe.xm-frame"
      shot("phone-carol-top")
      page.execute_script("document.querySelector('[data-testid=christmas-song]').scrollIntoView({block: 'start', behavior: 'instant'})")
      shot("phone-carol-song")

      find("[data-testid=christmas-share-picture]").click
      assert_selector "[data-testid=christmas-card-sheet], .xmas-card-sheet", wait: 10
      assert_equal "/christmas", page.current_path
      shot("phone-share-sheet")
    end
  end

  test "a 12 Days day for a member, and the song plays in place" do
    member = create_member("xmas_phone", created_at: 30.days.ago)
    member.update_columns(welcomed_at: Time.current, tour_completed_at: Time.current, onboarding_dismissed_at: Time.current)
    login_as member, scope: :user
    travel_to(Time.utc(2026, 12, 14, 9)) do
      phone!
      visit christmas_path
      assert_selector ".xm-gift", text: "Hope"
      assert_selector "[data-testid=christmas-share-status]"
      assert_equal 390, page.evaluate_script("document.documentElement.scrollWidth")
      shot("phone-day12-top")
      page.execute_script("document.querySelector('.xm-share').scrollIntoView({block: 'end', behavior: 'instant'})")
      shot("phone-day12-share")
      page.execute_script("document.querySelector('[data-testid=christmas-play]').click()")
      assert_selector "iframe.xm-frame[src*='youtube-nocookie.com/embed/5Vwu-t7QRaE']"
    end
  end

  test "reduced motion still shows everything" do
    travel_to(Time.utc(2026, 12, 25, 9)) do
      page.driver.browser.execute_cdp("Emulation.setEmulatedMedia", features: [ { name: "prefers-reduced-motion", value: "reduce" } ])
      phone!
      visit christmas_path
      assert_selector ".xm-gift", text: "A Saviour"
      assert_text "On Christmas Day, my True Love gave to me"
      shot("phone-christmas-day")
    end
  ensure
    page.driver.browser.execute_cdp("Emulation.setEmulatedMedia", features: [])
  end
end
