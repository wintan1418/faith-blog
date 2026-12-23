# frozen_string_literal: true

require "application_system_test_case"

# The community pages fit a phone screen, and the invite page reads right.
class CommunityPageWidthTest < ApplicationSystemTestCase
  include Warden::Test::Helpers

  setup { ENV["AI_MODERATION_STUB"] = "1" }
  teardown { Warden.test_reset! }

  def phone! = page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride", width: 390, height: 844, deviceScaleFactor: 2, mobile: true)
  def overflow = page.evaluate_script("document.documentElement.scrollWidth - document.documentElement.clientWidth")

  test "the community pages and the invite page fit a phone screen" do
    owner = create_member("community_width_owner", welcomed_at: Time.current, tour_completed_at: Time.current,
                                                   onboarding_dismissed_at: Time.current, seen_release_id: Announcement.maximum(:id).to_i)
    community = Community.create!(name: "Grace Chapel Youth Fellowship", owner: owner, kind: :church, description: "Our youth family, every Friday")
    community.community_memberships.create!(user: owner, role: :owner)
    community.breaths.create!(user: owner, body: "Youth night moves to Friday 6pm this week. Bring a friend who has never been.")
    community.prayers.create!(user: owner, title: "For my mother's healing", details: "She is in hospital this week.")

    phone!
    visit community_invite_path(code: community.invite_code)
    assert_text "Join Brethreign free and come in"
    assert_operator overflow, :<=, 0, "invite page scrolls sideways"
    shot = ENV["SHOT_DIR"]
    snap = ->(name) { (sleep(3.5) && page.save_screenshot(File.join(shot, name))) if shot } # after the splash
    snap.("community-invite.png")

    login_as owner, scope: :user
    [ communities_path, community_path(community), community_path(community, tab: "prayers"), community_path(community, tab: "members") ].each_with_index do |path, i|
      visit path
      assert_selector ".cm, .csl" # a community itself uses the channel layout (.csl) since #464
      assert_operator overflow, :<=, 0, "#{path} scrolls sideways by #{overflow}px"
      snap.("community-#{i}.png")
    end
  end
end
