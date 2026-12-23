# frozen_string_literal: true

require "application_system_test_case"

# People by country as members use it: the feed card (Yes / Change / Not now),
# the country chips and the "More" sheet on People, and the fellow countrymen
# row, on a 390px phone and a desktop, without the page scrolling sideways.
class PeopleCountrySystemTest < ApplicationSystemTestCase
  include Warden::Test::Helpers

  SHOTS = ENV["COUNTRY_SHOTS"]
  SEEN = { welcomed_at: Time.current, tour_completed_at: Time.current, onboarding_dismissed_at: Time.current }.freeze

  setup do
    @me = create_member("pcs_me", **SEEN)
    { "pcs_jordan" => "Atlanta, Georgia, United States", "pcs_maya" => "Houston, Texas, United States",
      "pcs_ade" => "Lagos, Nigeria", "pcs_ella" => "London, United Kingdom" }.each do |name, place|
      create_member(name, **SEEN).profile.update!(location: place, country_code: CountryNames.code_for(place.split(",").last),
                                                  bio: "Building things with good people.")
    end
    Ahoy::Visit.create!(user: @me, visit_token: SecureRandom.hex(8), visitor_token: SecureRandom.hex(8), country: "US", started_at: 1.hour.ago)
    login_as @me, scope: :user
  end

  teardown { Warden.test_reset! }

  def phone
    page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride", width: 390, height: 844, deviceScaleFactor: 2, mobile: true)
  end

  def desktop
    page.driver.browser.execute_cdp("Emulation.clearDeviceMetricsOverride")
    page.driver.browser.manage.window.resize_to(1280, 900)
  end

  def theme!(dark)
    page.execute_script("for (const el of [document.documentElement, document.body]) { el.classList.toggle('theme-dark', #{dark}); el.classList.toggle('theme-light', #{!dark}) }")
  end

  def no_sideways_scroll!
    assert_operator page.evaluate_script("document.documentElement.scrollWidth"), :<=, page.evaluate_script("window.innerWidth") + 1
  end

  # The desktop navbar already runs a few px wide on its own; check only what this adds.
  def fits_width!(*selectors)
    width = page.evaluate_script("window.innerWidth")
    selectors.each do |sel|
      right = page.evaluate_script("Math.max(0, ...[...document.querySelectorAll(#{sel.to_json})].map(e => e.getBoundingClientRect().right))")
      assert_operator right, :<=, width, "#{sel} runs past the screen"
    end
  end

  def shoot(name, selector = nil)
    return unless SHOTS

    page.execute_script(<<~JS)
      document.querySelectorAll("#fc-splash, [class*='celebrat'], [data-controller*='celebration'], [class*='snow']").forEach(el => el.remove());
      #{selector ? "document.querySelector(#{selector.to_json})?.scrollIntoView({ block: 'center', behavior: 'instant' });" : 'window.scrollTo(0, 0);'}
    JS
    sleep 0.3
    page.save_screenshot(File.join(SHOTS, name))
  end

  test "the feed card: Not now, Undo, Change to another country" do
    phone
    visit feed_path
    within("[data-testid=country-prompt]") { assert_text "Are you in the United States?" }
    no_sideways_scroll!
    shoot("feed-card-phone-light.png", "[data-testid=country-prompt]")
    theme!(true)
    shoot("feed-card-phone-dark.png", "[data-testid=country-prompt]")
    theme!(false)

    within("[data-testid=country-prompt]") { click_on "Not now" }
    assert_text "We'll ask again in 30 days."
    click_on "Undo"
    within("[data-testid=country-prompt]") { assert_text "Are you in the United States?" }

    within("[data-testid=country-prompt]") { click_on "Change" }
    find(".pc-sheet-search").fill_in(with: "canad")
    assert_selector ".pc-sheet-row", text: "Canada", visible: true
    assert_no_selector ".pc-sheet-row", text: "Nigeria", visible: true
    shoot("change-sheet-phone.png")
    find(".pc-sheet-row", text: "Canada").click
    assert_text "Thanks. Your profile now shows Canada."
    assert_equal "CA", @me.profile.reload.country_code
  end

  test "Yes, then People shows fellow countrymen and filters by country" do
    phone
    visit feed_path
    within("[data-testid=country-prompt]") { click_on "Yes" }
    assert_text "Thanks. Your profile now shows United States."
    assert_equal "US", @me.profile.reload.country_code

    visit people_path
    assert_selector ".pc-chip", text: "Your country"
    assert_selector ".pc-mates-title", text: "People from the United States"
    assert_selector ".pc-mate-name", count: 2
    no_sideways_scroll!
    shoot("people-phone-light.png")
    shoot("countrymen-phone-light.png", ".pc-mates")
    theme!(true)
    shoot("people-phone-dark.png")
    theme!(false)

    find(".pc-chip", text: "Your country").click
    assert_selector ".pc-heading", text: "People from the United States"
    assert_selector ".fc-people-meta", text: "🇺🇸 Atlanta"
    assert_no_text "pcs_ade"
    no_sideways_scroll!
    shoot("people-us-phone.png")

    click_on "More"
    find(".pc-sheet-search").fill_in(with: "nige")
    find(".pc-sheet-row", text: "Nigeria").click
    assert_selector ".pc-heading", text: "People from Nigeria"
    assert_selector ".fc-people-meta", text: "🇳🇬 Lagos"

    desktop
    visit people_path
    fits_width!(".pc-chips", ".pc-mates", ".fc-people-list")
    shoot("people-desktop-light.png")
    theme!(true)
    shoot("people-desktop-dark.png")
  end
end
