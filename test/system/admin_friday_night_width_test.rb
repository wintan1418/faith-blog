# frozen_string_literal: true

require "application_system_test_case"

# Admin → Friday Night Live fits a phone: change the activity or skip a week.
class AdminFridayNightWidthTest < ApplicationSystemTestCase
  include Warden::Test::Helpers

  test "the next four Fridays fit a 390px screen; skip and change work" do
    admin = create_member("fnl_phone_admin", role: :admin, welcomed_at: Time.current, tour_completed_at: Time.current, onboarding_dismissed_at: Time.current)
    login_as admin, scope: :user
    page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride", width: 390, height: 844, deviceScaleFactor: 2, mobile: true)

    visit admin_friday_nights_path
    assert_text "8pm Lagos · 7pm London"
    assert_equal 4, all(".fc-cms-row").size
    assert_operator page.evaluate_script("document.documentElement.scrollWidth"), :<=, 391

    first_night = FridayNight.order(:night_on).first
    within("##{ActionView::RecordIdentifier.dom_id(first_night)}") { click_button "Skip this week" }
    assert_text "is skipped"
    assert first_night.reload.skipped?

    within("##{ActionView::RecordIdentifier.dom_id(first_night)}") do
      click_button "Bring back"
    end
    # Wait for the saved notice itself: the date (and the activity names in the
    # select) are already on the page, so waiting for them doesn't wait for the save.
    assert_text "#{first_night.night_on.strftime('%a %b %-d')}: #{first_night.name}."
    assert_not first_night.reload.skipped?
    within("##{ActionView::RecordIdentifier.dom_id(first_night)}") do
      find("select").select("Toon premiere")
      click_button "Save"
    end
    assert_text "#{first_night.night_on.strftime('%a %b %-d')}: Toon premiere."
    assert_equal "toon", first_night.reload.activity
    assert_not first_night.skipped?
    assert_operator page.evaluate_script("document.documentElement.scrollWidth"), :<=, 391
  ensure
    Warden.test_reset!
  end
end
