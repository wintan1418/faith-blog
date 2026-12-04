require "application_system_test_case"

class LiveEventTest < ApplicationSystemTestCase
  include Warden::Test::Helpers

  setup do
    ENV["AI_MODERATION_STUB"] = "1"
    @event = LiveEvent.create!(title: "The Experience", slug: "the-experience", tagline: "A night of worship.",
                               host_note: "Welcome! Share the moments.", starts_at: 10.minutes.ago, ends_at: 5.hours.from_now)
    @member = create_member("live_sys", welcomed_at: Time.current, seen_release_id: Announcement.maximum(:id).to_i,
                                        tour_completed_at: Time.current, onboarding_dismissed_at: Time.current)
    login_as @member, scope: :user
  end

  teardown { Warden.test_reset! }

  test "check in and post a moment; it appears on the wall live" do
    visit feed_path
    find("a.lv-banner").click
    assert_selector ".lv-status.is-live"
    assert_selector "[data-live-watching]", text: "1"
    click_on "I'm there"
    assert_selector ".lv-checkin-btn.is-on", text: "I'm there"
    assert_selector ".lv-counts", text: "1 there"
    find(".lv-input").fill_in(with: "Nathaniel Bassey just came on ")
    find(".lv-emoji[data-emoji='🔥']").click
    click_on "Share"
    assert_selector "#live_updates .lv-update-text", text: "Nathaniel Bassey just came on"
    assert_equal "", find(".lv-input").value

    find(".lv-cheer[data-emoji='🔥']").click
    assert_selector "#live_burst .lv-float", text: "🔥"
    assert_selector ".lv-cheer-count strong", text: "1"
  end
end
