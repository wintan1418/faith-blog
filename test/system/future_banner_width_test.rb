# frozen_string_literal: true

require "application_system_test_case"

class FutureBannerWidthTest < ApplicationSystemTestCase
  include Warden::Test::Helpers

  teardown { Warden.test_reset! }

  test "the tour banner fits a phone and closes" do
    member = create_member("future_banner_phone", created_at: 30.days.ago)
    member.update_columns(welcomed_at: Time.current, tour_completed_at: Time.current, onboarding_dismissed_at: Time.current)
    # Nothing else asking for attention: email verified, and the hello card closed.
    member.mark_email_verified!
    member.dismiss_card!(FeedController::FIRST_BREATH_CARD_KEY)
    login_as member, scope: :user
    page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride", width: 390, height: 844, deviceScaleFactor: 2, mobile: true)
    visit feed_path
    assert_selector "[data-testid=future-banner]"
    assert_equal 390, page.evaluate_script("document.documentElement.scrollWidth")
    banner = find("[data-testid=future-banner]")
    page.execute_script("arguments[0].scrollIntoView({block: 'center', behavior: 'instant'})", banner)
    if (dir = ENV["FUTURE_SHOTS"])
      sleep 4
      page.save_screenshot(File.join(dir, "future-banner-phone.png"))
    end
    # Splash and the push prompt can sit over the feed; the close button's own
    # behaviour is what matters here.
    page.execute_script("arguments[0].click()", banner.find("button[aria-label=Close]"))
    assert_no_selector "[data-testid=future-banner]"
    assert_eventually { member.reload.card_dismissed?("future-tour-2026") }
  end

  private

  def assert_eventually(timeout: 3)
    deadline = Time.current + timeout
    until yield
      raise Minitest::Assertion, "condition never became true" if Time.current > deadline
      sleep 0.1
    end
  end
end
