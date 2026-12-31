# frozen_string_literal: true

require "test_helper"

class ProfileViewsPageTest < ActionDispatch::IntegrationTest
  BROWSER = "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1"

  setup { ENV["AI_MODERATION_STUB"] = "1" }
  teardown { ENV.delete("AI_MODERATION_STUB") }

  test "visiting a profile records the view; the owner sees who, their widget and the stats" do
    owner = create_member("page_owner")
    fan = create_member("page_fan")
    fan.profile.update!(city: cities(:lagos))
    sign_in fan
    get user_path(owner.username), headers: { "HTTP_REFERER" => "http://www.example.com/search?q=x", "User-Agent" => BROWSER }
    assert_response :success
    assert_select "[data-testid=profile-views-widget]", count: 0, message: "only the owner sees it"
    assert_equal 1, ProfileView.where(viewed: owner, viewer: fan, source: "search").count
    sign_out fan

    sign_in owner
    get user_path(owner.username, tab: "about"), headers: { "User-Agent" => BROWSER } # "Just for you"
    assert_select "[data-testid=profile-views-widget]", text: /1 profile view this week/
    assert_equal 1, ProfileView.where(viewed: owner).count, "own visits don't count"

    get profile_views_path(days: 7)
    assert_response :success
    assert_select ".pv-viewer-name", fan.display_name
    assert_select ".pv-groups-soon", message: "one viewer is too few to group"
    assert_select ".pv-range.is-on", "7 days"
  end

  test "browse privately and alerts in settings" do
    me = create_member("private_pat")
    sign_in me
    patch settings_notifications_path, params: { email_notifications_enabled: "1", browse_privately: "1", profile_view_alerts: "0" }
    assert me.profile.reload.browse_privately?
    assert me.reload.card_dismissed?(ProfileViews::OPT_OUT_KEY)
  end

  test "the stats page is for signed-in owners only" do
    get profile_views_path
    assert_redirected_to new_user_session_path
  end
end
