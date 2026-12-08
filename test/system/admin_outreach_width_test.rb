# frozen_string_literal: true

require "application_system_test_case"

# Admin → Outreach fits a phone: the founder sends invitations from his phone.
class AdminOutreachWidthTest < ApplicationSystemTestCase
  include Warden::Test::Helpers

  test "the outreach list, form and preview fit a 390px screen, and the template fills in" do
    admin = create_member("outreach_phone_admin", role: :admin, welcomed_at: Time.current, tour_completed_at: Time.current, onboarding_dismissed_at: Time.current)
    OutreachInvite.create!(organisation_name: "A Very Long Organisation Name For Testing Wrapping Behaviour", email: "someone.with.a.long.address@example-organisation.example",
                           kind: :organisation, subject: "Hello", body: "Hi {{invite_link}}", sent_by: admin)
    login_as admin, scope: :user
    page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride", width: 390, height: 844, deviceScaleFactor: 2, mobile: true)

    visit admin_outreach_invites_path
    assert_text "A Very Long Organisation Name"
    assert_operator page.evaluate_script("document.documentElement.scrollWidth"), :<=, 391

    visit new_admin_outreach_invite_path
    fill_in "Organisation", with: "Grace Chapel"
    fill_in "Contact's name", with: "Pastor Ade"
    assert_equal "A free private community for Grace Chapel on Brethreign", find_field("Subject").value
    assert_match(/\ADear Pastor Ade,/, find_field("Message").value)
    assert_operator page.evaluate_script("document.documentElement.scrollWidth"), :<=, 391

    fill_in "Email", with: "ade@gracechapel.example"
    click_button "Preview"
    assert_text "Send to ade@gracechapel.example"
    assert_operator page.evaluate_script("document.documentElement.scrollWidth"), :<=, 391
  ensure
    Warden.test_reset!
  end

  test "the share panel fits a phone and makes a link for one organisation" do
    boss = create_member("outreach_phone_boss", role: :super_admin, welcomed_at: Time.current, tour_completed_at: Time.current, onboarding_dismissed_at: Time.current)
    login_as boss, scope: :user
    page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride", width: 390, height: 844, deviceScaleFactor: 2, mobile: true)
    visit admin_outreach_invites_path
    assert_text "Invite an organisation"
    assert_button "Copy link"
    assert_link "WhatsApp"
    assert_operator page.evaluate_script("document.documentElement.scrollWidth"), :<=, 391

    find("summary", text: "Make a link for one organisation").click
    fill_in "Organisation", with: "City Campus Club"
    click_button "Make the link"
    assert_selector "#made-link", text: "City Campus Club"
    assert_operator page.evaluate_script("document.documentElement.scrollWidth"), :<=, 391
  ensure
    Warden.test_reset!
  end
end
