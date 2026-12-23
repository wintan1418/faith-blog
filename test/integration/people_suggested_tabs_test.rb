# frozen_string_literal: true

require "test_helper"

class PeopleSuggestedTabsTest < ActionDispatch::IntegrationTest
  setup { ENV["AI_MODERATION_STUB"] = "1" }
  teardown { ENV.delete("AI_MODERATION_STUB") }

  test "tabs, and every reason as a chip; Near you keeps only people nearby" do
    me = create_member("tab_tester")
    me.profile.update!(city: cities(:lagos), skills: %w[Ruby Design])
    neighbour = create_member("near_nia")
    neighbour.profile.update!(city: cities(:lagos), skills: %w[Ruby], city_visibility: :everyone)
    coder = create_member("far_coder")
    coder.profile.update!(city: cities(:toronto), skills: %w[Ruby])
    sign_in me

    get suggested_people_path
    assert_response :success
    assert_select ".pys-tab.is-on", "For you"
    assert_select ".bys-name", text: neighbour.display_name
    assert_select ".bys-chip", minimum: 1

    get suggested_people_path(tab: "near")
    assert_select ".pys-tab.is-on", "Near you"
    assert_select ".bys-name", text: neighbour.display_name
    assert_select ".bys-name", text: coder.display_name, count: 0
  end

  test "settings: nearby alerts and being suggested, both ways" do
    me = create_member("settings_sam")
    me.profile.update!(city: cities(:lagos))
    sign_in me
    patch settings_notifications_path, params: { email_notifications_enabled: "1", people_near_you: "0", show_in_nearby: "1" }
    assert me.reload.card_dismissed?(PeopleNearYou::OPT_OUT_KEY)
    assert me.profile.reload.show_in_nearby?
    patch settings_notifications_path, params: { email_notifications_enabled: "1", people_near_you: "1", show_in_nearby: "0" }
    assert_not me.reload.card_dismissed?(PeopleNearYou::OPT_OUT_KEY)
    assert_not me.profile.reload.show_in_nearby?
  end
end
