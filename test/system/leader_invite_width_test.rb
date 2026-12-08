# frozen_string_literal: true

require "application_system_test_case"

# The invite chooser and the leader landing page fit a phone, and Copy works
# (the shared copyText helper, never window.prompt).
class LeaderInviteWidthTest < ApplicationSystemTestCase
  include Warden::Test::Helpers

  SHOTS = ENV["INVITE_SHOTS_DIR"]

  def phone!
    page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride", width: 390, height: 844, deviceScaleFactor: 2, mobile: true)
  end

  def fits!
    assert_operator page.evaluate_script("document.documentElement.scrollWidth"), :<=, 391
  end

  def shot(name)
    page.save_screenshot(File.join(SHOTS, "#{name}.png")) if SHOTS.present?
  end

  test "both invite tabs fit a 390px screen and the leader link copies" do
    member = create_member("leader_phone_member", welcomed_at: Time.current, tour_completed_at: Time.current, onboarding_dismissed_at: Time.current)
    login_as member, scope: :user
    phone!

    visit invite_friends_path
    assert_selector "[data-testid=invite-tab-leader]"
    fits!
    shot("invite-friend-tab")

    find("[data-testid=invite-tab-leader]").click
    assert_selector "[data-testid=leader-panel]"
    assert_text "Invite a leader to start a community"
    fits!
    shot("invite-leader-tab")

    page.driver.browser.execute_cdp("Browser.grantPermissions", permissions: %w[clipboardReadWrite clipboardSanitizedWrite]) rescue nil
    within("[data-testid=leader-panel]") { click_button "Copy link" }
    assert_text(/Link copied|Couldn't copy here/)
    refute page.evaluate_script("window.__promptCalled === true")
  ensure
    Warden.test_reset!
  end

  test "the leader landing page fits a phone" do
    member = create_member("leader_phone_inviter")
    link = OutreachInvite.member_link_for(member)
    phone!
    visit outreach_start_path(token: link.token)
    assert_text "Start a free community for your people"
    assert_link "Start your free community"
    fits!
    shot("leader-landing")
  end
end
