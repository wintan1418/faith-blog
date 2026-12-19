require "test_helper"

class InviteLinkPausedTest < ActionDispatch::IntegrationTest
  test "an adult whose account is limited is told the link is paused, not that they must be 18" do
    member = create_member("inv_limited")
    member.risk_profile.update!(risk_level: "restricted", risk_score: 0.6)
    sign_in member
    get invitations_path
    assert_select "[data-testid=invite-link-paused]"
    assert_no_match "once you're 18", response.body
  end
end
