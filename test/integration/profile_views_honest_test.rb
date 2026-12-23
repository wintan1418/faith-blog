# frozen_string_literal: true

require "test_helper"

# The stats page shows people, not percentages, and only groups viewers once
# a few have looked.
class ProfileViewsHonestTest < ActionDispatch::IntegrationTest
  setup do
    @me = create_member("pvh_owner")
    sign_in @me
  end

  def view_from(name, city)
    ProfileView.create!(viewed: @me, viewer: create_member(name), viewed_on: Date.current, source: "search", viewer_city: city)
  end

  test "with fewer than three viewers the groupings wait" do
    view_from("pvh_one", "Ondo")
    get profile_views_path
    assert_response :success
    assert_select ".pv-groups-soon"
    assert_select ".pv-share", 0
    assert_no_match(/views on your breaths/, response.body)
  end

  test "from three viewers the groupings show people" do
    view_from("pvh_a", "Lagos")
    view_from("pvh_b", "Lagos")
    view_from("pvh_c", "Accra")
    get profile_views_path
    assert_select ".pv-groups-soon", 0
    assert_select "h2", text: "Where your viewers are"
    assert_select ".pv-share-pct", text: "2 people"
    assert_select ".pv-share-pct", text: "1 person"
  end
end
