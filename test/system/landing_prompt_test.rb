# frozen_string_literal: true

require "application_system_test_case"

# The welcome page invites visitors to join after a while (half way down the
# page, or ~10 seconds in): once a week at most, "Not now" snoozes it, and on
# phones a Join bar stays pinned once the hero's buttons scroll away.
# The scroll story at "/" has its own closing invitation instead, so this runs
# on the classic welcome page, which still carries the prompt.
class LandingPromptTest < ApplicationSystemTestCase
  test "half way down the page the invitation opens; Not now snoozes it" do
    page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride", width: 390, height: 844, deviceScaleFactor: 2, mobile: true)
    visit classic_home_path
    assert_selector ".lp-prompt", visible: :hidden
    page.execute_script("window.scrollTo(0, document.documentElement.scrollHeight * 0.6)")
    assert_selector ".lp-prompt.is-open", visible: true
    assert_selector ".lp-prompt a", text: /Join free/
    assert_selector ".lp-prompt", text: /get the (app|Android app|iPhone app)/i
    # The pinned bar steps aside while the invitation is open.
    assert_selector ".lp-sticky", visible: :hidden

    click_on "Not now"
    assert_no_selector ".lp-prompt", visible: true
    assert_selector ".lp-sticky", visible: true # past the hero on a phone

    visit classic_home_path
    page.execute_script("window.scrollTo(0, document.documentElement.scrollHeight * 0.6)")
    sleep 0.6
    assert_no_selector ".lp-prompt", visible: true # snoozed for a week
  ensure
    page.driver.browser.execute_cdp("Emulation.clearDeviceMetricsOverride")
  end
end
