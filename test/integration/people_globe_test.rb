# frozen_string_literal: true

require "test_helper"

# The People globe: a dot per country with members, never a number.
class PeopleGlobeTest < ActionDispatch::IntegrationTest
  setup do
    Rails.cache.clear
    @us = create_member("globe_us").tap { |u| u.profile.update!(country_code: "US") }
    @ng = create_member("globe_ng").tap { |u| u.profile.update_columns(signin_country: "NG") }
    @kid = create_member("globe_kid").tap { |u| u.profile.update!(country_code: "JP", birth_year: Date.current.year - 14) }
    @hidden = create_member("globe_hidden").tap { |u| u.profile.update!(country_code: "FR", city_visibility: :only_me) }
    sign_in create_member("globe_viewer")
  end

  test "a dot for each country with listed members, linking to People there" do
    get people_path

    assert_select ".pgl [data-controller=people-globe]"
    assert_select "a.pgl-pin", 2
    assert_select "a.pgl-pin[href='#{people_path(country: "US")}'][aria-label='People from the United States']"
    assert_select "a.pgl-pin[href='#{people_path(country: "NG")}']"
    assert_select "a.pgl-pin[href*='JP']", 0
    assert_select "a.pgl-pin[href*='FR']", 0
  end

  test "no numbers anywhere on the globe" do
    get people_path
    assert_no_match(/\d/, css_select(".pgl").text)
  end

  test "not shown while searching or looking at one country" do
    get people_path(country: "US")
    assert_select ".pgl", 0
    get people_path(q: "globe")
    assert_select ".pgl", 0
  end

  test "dots on the far side of the globe are worked out, and countries have a place" do
    helper = Object.new.extend(PeopleGlobeHelper)
    _, _, front = helper.globe_project(6.45, 3.4, 3.4)
    assert front
    _, _, back = helper.globe_project(6.45, 3.4, 183.4)
    assert_not back
    assert_equal [ 6.45, 3.4 ], CountryNames.point("NG")
    assert_nil CountryNames.point("ZZ")
  end
end
