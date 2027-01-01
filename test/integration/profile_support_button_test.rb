require "test_helper"

class ProfileSupportButtonTest < ActionDispatch::IntegrationTest
  APP_UA = "Mozilla/5.0 (iPhone) Hotwire Native iOS; Turbo Native iOS; BrethReign/1.0"

  test "in the apps, Give to Brethreign in the profile menu opens the phone's browser" do
    member = create_member("support_pill")
    sign_in member
    get user_path(member.username), headers: { "User-Agent" => APP_UA }
    assert_select ".pa-menu a.pa-menu-give[href='https://www.brethreign.com/donation']", text: /Give to Brethreign/
    assert_select ".pa-menu a", text: "Create a page"
    assert_select ".pa-menu-sheet > a:first-child[data-testid=profile-menu-give]", text: /Opens in your browser/ # first, and says where it goes
  end

  test "on the web the profile menu links to the giving page here" do
    member = create_member("support_web")
    sign_in member
    get user_path(member.username)
    assert_select ".pa-menu a.pa-menu-give[href=?]", donation_path
    assert_select "[data-testid=profile-menu-give]", text: /Opens in your browser/, count: 0
  end

  test "visitors find Give in the menu too, and the founder's profile has Support Brethreign" do
    founder = create_member("support_founder")
    founder.update_columns(role: User.roles.fetch("super_admin"))
    visitor = create_member("support_visitor")
    sign_in visitor

    get user_path(founder.username), headers: { "User-Agent" => APP_UA }
    assert_select ".pa-actions a.pa-support[href='https://www.brethreign.com/donation']", text: /Support Brethreign/
    assert_select ".pa-menu a.pa-menu-give"

    get user_path(create_member("support_other").username)
    assert_select ".pa-support", count: 0
  end
end
