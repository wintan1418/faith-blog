# frozen_string_literal: true

require "application_system_test_case"

# Using the feed card "Add your city" for real: type, pick from the list,
# Save, at phone width; and Not now.
class CityPromptSystemTest < ApplicationSystemTestCase
  include Warden::Test::Helpers

  SHOTS = ENV["CITY_PROMPT_SHOTS"]

  driven_by :selenium, using: :headless_chrome, screen_size: [ 390, 844 ]

  setup do
    @me = create_member("cyps_me", welcomed_at: Time.current, seen_release_id: Announcement.maximum(:id).to_i,
                                   tour_completed_at: Time.current, onboarding_dismissed_at: 1.day.ago, created_at: 30.days.ago)
    @me.profile.update_columns(country_code: "US", city_id: nil, location: nil)
    City.create!(geonames_id: 9_300_101, name: "Atlanta", country_code: "US", country_name: "United States",
                 admin1_code: "GA", admin1_name: "Georgia", lat: 33.75, lng: -84.39, population: 500_000)
    login_as @me, scope: :user
  end

  teardown { Warden.test_reset! }

  def shot(name)
    page.save_screenshot(File.join(SHOTS, "#{name}.png")) if SHOTS
  end

  test "pick a city from the list and save it" do
    visit feed_path
    card = find("[data-testid=city-prompt]")
    card.scroll_to(card, align: :center)
    shot("phone-light-asking")
    within(card) do
      find("input[role=combobox]").send_keys("Atla")
      find(".cp-list [role=option]", text: /Atlanta/, match: :first).click
      shot("phone-light-picked")
      click_button "Save"
    end
    assert_selector "[data-testid=city-prompt]", text: /Your card now shows Atlanta, United States/
    shot("phone-light-saved")
    assert_equal "Atlanta", @me.profile.reload.city&.name
  end

  test "Not now hides the card" do
    visit feed_path
    within("[data-testid=city-prompt]") { click_button "Not now" }
    assert_selector "[data-testid=city-prompt]", text: /ask again in 30 days/
    assert @me.profile.reload.city_prompt_hidden_until.future?
  end
end
