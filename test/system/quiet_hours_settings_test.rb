# frozen_string_literal: true

require "application_system_test_case"

# Quiet hours in Notification settings, used at phone and desktop sizes:
# change the window, turn it off, and it saves without touching email.
module QuietHoursSettingsChecks
  extend ActiveSupport::Concern

  included do
    include Warden::Test::Helpers

    setup do
      seen = { welcomed_at: Time.current, seen_release_id: Announcement.maximum(:id).to_i,
               tour_completed_at: Time.current, onboarding_dismissed_at: Time.current }
      @me = create_member("qhs_me", time_zone: "Europe/London", **seen)
      login_as @me, scope: :user
    end

    teardown { Warden.test_reset! }

    test "change the quiet hours window and save" do
      visit edit_settings_notifications_path
      execute_script("document.getElementById('fc-splash')?.remove()")
      within("#quiet-hours") do
        assert_text "Hold notifications during quiet hours"
        assert_text "London (GMT)"
        select "11:00 pm", from: "quiet_hours_start"
        select "6:00 am", from: "quiet_hours_end"
      end
      # The section itself fits its column (nothing pokes out sideways).
      overflow = evaluate_script("(() => { const s = document.getElementById('quiet-hours'); return s.scrollWidth - s.clientWidth })()")
      assert_operator overflow, :<=, 1
      execute_script("document.getElementById('quiet-hours').scrollIntoView({ block: 'center', behavior: 'instant' })") if ENV["SHOTS"]
      save_screenshot(Rails.root.join("tmp/screenshots/quiet_hours_#{page.current_window.size.first}.png").to_s) if ENV["SHOTS"]
      click_on "Save Changes"
      assert_text "Notification settings updated."
      @me.reload
      assert_equal [ 23, 6 ], [ @me.quiet_hours_start, @me.quiet_hours_end ]
      assert @me.quiet_hours_enabled?
      assert @me.email_notifications_enabled?

      find("#quiet_hours_enabled").click
      click_on "Save Changes"
      assert_text "Notification settings updated."
      assert_not @me.reload.quiet_hours_enabled?
    end
  end
end

class QuietHoursSettingsPhoneTest < ApplicationSystemTestCase
  driven_by :selenium, using: :headless_chrome, screen_size: [ 390, 844 ], options: { name: :quiet_hours_phone } do |o|
    o.add_emulation(device_metrics: { width: 390, height: 844, pixelRatio: 2, touch: true })
  end

  include QuietHoursSettingsChecks
end

class QuietHoursSettingsDesktopTest < ApplicationSystemTestCase
  driven_by :selenium, using: :headless_chrome, screen_size: [ 1280, 820 ], options: { name: :quiet_hours_desktop }

  include QuietHoursSettingsChecks
end
