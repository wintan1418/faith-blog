# frozen_string_literal: true

require "application_system_test_case"

# On a phone the Save button is far below the top of the profile form. A save
# that fails, or a "Show me" that couldn't turn on, must come into view there.
class ProfileSaveErrorsTest < ApplicationSystemTestCase
  include Warden::Test::Helpers

  setup do
    ENV["AI_MODERATION_STUB"] = "1"
    @member = create_member("pse_member", welcomed_at: Time.current, tour_completed_at: Time.current,
                                          onboarding_dismissed_at: Time.current, seen_release_id: Announcement.maximum(:id).to_i,
                                          dark_mode: ENV["PSE_DARK"] == "1")
    @member.profile.update!(birth_year: Date.current.year - 30)
    login_as @member, scope: :user
  end

  teardown { Warden.test_reset! }

  def phone! = page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride", width: 390, height: 844, deviceScaleFactor: 2, mobile: true)

  def in_view?(selector)
    page.evaluate_script(<<~JS)
      (() => {
        const el = document.querySelector(#{selector.to_json})
        if (!el) return false
        const r = el.getBoundingClientRect()
        return r.top >= 0 && r.bottom <= window.innerHeight
      })()
    JS
  end

  def assert_comes_into_view(selector)
    deadline = Time.current + 4
    sleep 0.1 until in_view?(selector) || Time.current > deadline
    assert in_view?(selector), "#{selector} is not on screen"
  end

  def snap(name)
    dir = ENV["SHOT_DIR"]
    page.save_screenshot(File.join(dir, "#{name}-#{ENV['PSE_DARK'] == '1' ? 'dark' : 'light'}.png")) if dir
  end

  def save_from_the_bottom
    page.execute_script("window.scrollTo(0, document.documentElement.scrollHeight)")
    click_button "Save Changes"
  end

  [ [ "phone", true ], [ "desktop", false ] ].each do |device, phone|
    test "on #{device}, a failed save brings the reason into view and keeps the new photo" do
      phone! if phone
      visit edit_settings_profile_path
      attach_file "profile[avatar]", Rails.root.join("test/fixtures/files/status-photo.jpg")
      fill_in "profile[bio]", with: "a" * 501
      save_from_the_bottom

      assert_selector "#profile_errors", text: "Your new photo is saved, but the rest wasn't"
      assert_comes_into_view "#profile_errors"
      assert_equal "profile_errors", page.evaluate_script("document.activeElement.id")
      assert_selector "p.pse-field-error", text: "Bio is too long"
      assert @member.profile.reload.avatar.attached?
      sleep 0.6
      snap("#{device}-failed-save")
    end

    test "on #{device}, Show me without a city saves the rest and points at the switch" do
      phone! if phone
      visit edit_settings_profile_path
      fill_in "profile[bio]", with: "Hello from the coast"
      fill_in "profile_location", with: "Nowhereville"
      find("label[for=profile_show_in_nearby]").click
      save_from_the_bottom

      assert_selector "#profile_nearby_note", text: Profile::NEARBY_NEEDS_CITY
      assert_comes_into_view "#profile_nearby_note"
      assert_equal "Hello from the coast", @member.profile.reload.bio
      refute @member.profile.show_in_nearby?
      sleep 0.6
      snap("#{device}-nearby-needs-city")
    end
  end
end
