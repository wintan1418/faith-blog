require "test_helper"

class ProfileSupportButtonTest < ActionDispatch::IntegrationTest
  APP_UA = "Mozilla/5.0 (iPhone) Hotwire Native iOS; Turbo Native iOS; BrethReign/1.0"

  test "in the apps, Support Brethreign gets its own full row on your profile" do
    member = create_member("support_pill")
    sign_in member
    get user_path(member.username), headers: { "User-Agent" => APP_UA }
    assert_select ".profile-owner-actions a.is-wide.profile-support-btn[href='https://www.brethreign.com/donation']", text: /Support Brethreign/
    assert_select ".profile-owner-actions a.is-wide", text: "Create a page"
  end

  test "on the web the header has Give, so the profile has no support button" do
    member = create_member("support_web")
    sign_in member
    get user_path(member.username)
    assert_select ".profile-support-btn", count: 0
  end
end
