# frozen_string_literal: true

require "application_system_test_case"

# The giving page as a visitor uses it: the Give button in the header, the
# currency tabs and copying the account details, signed out.
class GivingPageTest < ApplicationSystemTestCase
  setup do
    page.driver.browser.execute_cdp("Browser.grantPermissions", permissions: %w[clipboardReadWrite clipboardSanitizedWrite]) rescue nil
  end

  test "a visitor finds Give in the header, switches currency and copies the details" do
    visit root_path
    assert_selector "header a.hp-give[href=\"#{donation_path}\"]"
    visit root_path(browse: 1)
    find("a.eg-give", match: :first).click
    assert_current_path donation_path
    assert_selector ".gv-goal-amount", text: "$30,000"

    find("#gv-tab-gbp").click
    assert_selector "#gv-panel-gbp", visible: true, text: "04-13-07"
    assert_selector "#gv-panel-ngn", visible: false
    within("#gv-panel-gbp") { find(".gv-field", text: "Sort code").find(".gv-copy").click }
    assert_selector "#gv-panel-gbp .gv-field", text: "Copied"
    assert_no_selector ".guest-gate-dialog[open]"

    find("#gv-tab-eur").click
    within("#gv-panel-eur") { click_on "Copy all details" }
    assert_selector "#gv-panel-eur .gv-copy-all", text: "Copied"
    if ENV["GIVE_SHOTS"]
      page.save_screenshot(Rails.root.join("tmp/give_desk.png"))
      page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride", width: 390, height: 3200, deviceScaleFactor: 1, mobile: true)
      visit donation_path
      sleep 1
      page.save_screenshot(Rails.root.join("tmp/give_phone.png"))
      page.driver.browser.execute_cdp("Emulation.clearDeviceMetricsOverride")
    end
  end
end
