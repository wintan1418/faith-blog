# frozen_string_literal: true

require "application_system_test_case"

# The starter kit (checklist, invite kit) and the poster fit a phone screen.
class CommunityStarterKitWidthTest < ApplicationSystemTestCase
  include Warden::Test::Helpers

  setup do
    @owner = create_member("kit_width_owner", welcomed_at: Time.current, tour_completed_at: Time.current, onboarding_dismissed_at: Time.current)
    @community = Community.create!(name: "Northvale Design Team", owner: @owner, kind: :workplace)
    @community.community_memberships.create!(user: @owner, role: :owner)
    @community.starter_kit.create_welcome_post!
    login_as @owner, scope: :user
  end

  teardown { Warden.test_reset! }

  test "the community page with the starter kit and the poster fit a phone" do
    page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride", width: 390, height: 844, deviceScaleFactor: 2, mobile: true)
    # The kit lives on the About and invite tab since the Communities layout (#464).
    visit community_path(@community, tab: "about")
    assert_selector "[data-testid=community-checklist]"
    find("[data-testid=community-invite-kit] summary").click
    assert_selector ".cm-template-text", count: 3
    assert_operator page.evaluate_script("document.documentElement.scrollWidth"), :<=, 391
    page.save_screenshot("/private/tmp/claude-501/-Users-mac/b2be5aed-379a-4802-9ddd-56b2714316c3/scratchpad/kit-shots/kit-phone-top.png") if ENV["KIT_SHOTS"]
    page.execute_script("document.querySelector('[data-testid=community-invite-kit]').scrollIntoView()")
    page.save_screenshot("/private/tmp/claude-501/-Users-mac/b2be5aed-379a-4802-9ddd-56b2714316c3/scratchpad/kit-shots/kit-phone-invite.png") if ENV["KIT_SHOTS"]

    visit poster_community_path(@community)
    assert_selector "[data-testid=community-poster] .qr svg"
    assert_operator page.evaluate_script("document.documentElement.scrollWidth"), :<=, 391
    page.save_screenshot("/private/tmp/claude-501/-Users-mac/b2be5aed-379a-4802-9ddd-56b2714316c3/scratchpad/kit-shots/poster-phone.png") if ENV["KIT_SHOTS"]
  end
end
