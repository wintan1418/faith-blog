# frozen_string_literal: true

require "application_system_test_case"

# Tap the first letter, then the last: the word is painted and struck off.
class WordHuntSystemTest < ApplicationSystemTestCase
  include Warden::Test::Helpers

  test "tracing a word marks it on the grid and in the list" do
    hunt = WordHunt::Generator.create!(random: Random.new(5))
    member = create_member("tracer", welcomed_at: Time.current, tour_completed_at: Time.current, onboarding_dismissed_at: Time.current)
    login_as member, scope: :user
    page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride", width: 390, height: 844, deviceScaleFactor: 2, mobile: true)
    visit word_hunt_path

    w = hunt.words.first
    last = [ w["r"] + w["dr"] * (w["word"].length - 1), w["c"] + w["dc"] * (w["word"].length - 1) ]
    tap_cell = ->(r, c) { page.execute_script("document.querySelector('.wh').dispatchEvent(new CustomEvent('word-hunt:pick', { detail: { r: #{r}, c: #{c} } }))") }
    tap_cell.(w["r"], w["c"])
    tap_cell.(*last)
    assert_selector ".wh-toast", text: "You found #{w['word']}"
    assert_selector "#wh-word-#{w['word']}.is-found", text: "tracer"
    assert_operator page.evaluate_script("document.documentElement.scrollWidth"), :<=, 391
  ensure
    Warden.test_reset!
  end
end
