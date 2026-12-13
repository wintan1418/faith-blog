# frozen_string_literal: true

require "application_system_test_case"

# A member with a 30-character username pushed the "just joined" card off the
# side of the screen on phones (Nov 2026).
class JoinCardLongNameTest < ApplicationSystemTestCase
  include Warden::Test::Helpers

  setup { ENV["AI_MODERATION_STUB"] = "1" }
  teardown do
    Warden.test_reset!
    page.driver.browser.execute_cdp("Emulation.clearDeviceMetricsOverride")
    page.driver.browser.manage.window.resize_to(1400, 1400)
  end

  test "a very long username in the just joined card fits a phone screen" do
    viewer = create_member("join_card_viewer", welcomed_at: Time.current, tour_completed_at: Time.current,
                                               onboarding_dismissed_at: Time.current, seen_release_id: Announcement.maximum(:id).to_i,
                                               email_verified_at: Time.current)
    # The "just joined" cards are shown to the founder only (the welcome-note sender).
    viewer.update_columns(role: User.roles[:super_admin])
    newcomer = create_member("abcdefghijklmnopqrstuvwxyz1234", welcomed_at: Time.current)
    Announcement.create!(kind: :new_member, user: newcomer, title: "#{newcomer.username} joined", published_at: 1.minute.ago)

    # Desktop Chrome won't shrink its window below ~500px, so emulate a 360px phone.
    page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride", width: 360, height: 780, deviceScaleFactor: 2, mobile: true)
    login_as viewer, scope: :user
    visit root_path
    assert_selector ".fc-join-card", text: "abcdefghijklmnopqrstuvwxyz1234"

    overflow = page.evaluate_script("document.documentElement.scrollWidth - document.documentElement.clientWidth")
    assert_operator overflow, :<=, 0, "the page scrolls sideways by #{overflow}px"
    card_right = page.evaluate_script("document.querySelector('.fc-join-card').getBoundingClientRect().right")
    close_right = page.evaluate_script("document.querySelector('.fc-join-card-close').getBoundingClientRect().right")
    assert_operator close_right, :<=, card_right + 0.5, "the close button sits outside the card"
    viewport = page.evaluate_script("document.documentElement.clientWidth")
    assert_operator card_right, :<=, viewport, "the card runs off the screen"
    text_overflow = page.evaluate_script("(e => e.scrollWidth - e.clientWidth)(document.querySelector('.fc-join-card-text'))")
    assert_operator text_overflow, :<=, 0, "the name spills out of the text box by #{text_overflow}px"
  end
end
