# frozen_string_literal: true

require "test_helper"

# Admin → Where members join from: each new member traced to their first visit.
class AdminJoinsTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  def member(name, **attrs) = User.create!(username: name, email: "#{name}@example.com", password: SecureRandom.base58(16), **attrs)

  def visit_for(user, token:, at:, **attrs)
    Ahoy::Visit.create!(visit_token: SecureRandom.uuid, visitor_token: token, user: user, started_at: at, **attrs)
  end

  setup do
    @admin = member("joins_admin", role: :admin, created_at: 1.year.ago)

    fb = member("from_fb")
    visit_for(nil, token: "t-fb", at: 2.days.ago, landing_page: "https://brethreign.com/?ref=fb", country: "US")
    visit_for(fb, token: "t-fb", at: 1.day.ago, landing_page: "https://brethreign.com/users/sign_up", country: "US")

    google = member("from_google")
    visit_for(google, token: "t-g", at: 1.day.ago, referring_domain: "www.google.com", landing_page: "https://brethreign.com/scripture/john-3-16", country: "NG")

    member("invited_one", invited_by: @admin)

    app = member("from_app")
    visit_for(app, token: "t-app", at: 1.hour.ago, platform: "ios_app", landing_page: "https://brethreign.com/", country: "GB")
  end

  test "the country a member gives on their profile beats the network they joined from" do
    City.create!(geonames_id: 9_000_101, name: "Sydney", country_code: "AU", country_name: "Australia",
                 admin1_code: "02", admin1_name: "New South Wales", lat: -33.9, lng: 151.2, population: 4_600_000)
    au = member("based_in_au")
    au.profile.update!(location: "Australia")
    visit_for(au, token: "t-au", at: 1.hour.ago, landing_page: "https://brethreign.com/", country: "NG")
    lagos = member("in_lagos")
    lagos.profile.update!(city: cities(:lagos))
    visit_for(lagos, token: "t-la", at: 1.hour.ago, landing_page: "https://brethreign.com/", country: "GB")

    rows = JoinSources.call(period: "30").index_by { |r| r.user.username }
    assert_equal "AU", rows["based_in_au"].country
    assert_equal "NG", rows["based_in_au"].connected_from
    assert_equal "NG", rows["in_lagos"].country
    assert_equal "NG", rows["from_google"].country, "no location given: the network's country"

    sign_in @admin
    get admin_joins_path
    assert_select "tr[data-name=based_in_au] td[data-label=Country]", text: /Australia.*Joined from.*Nigeria/m
  end

  test "admins see countries, channels, platforms and first pages; members can't" do
    sign_in @admin
    get admin_joins_path
    assert_response :success
    assert_select ".jn-big", text: /4\s+new members/
    assert_select ".jn-label", text: "Facebook"
    assert_select ".jn-label", text: "Google search"
    assert_select ".jn-label", text: "Invited by a member"
    assert_select ".jn-label", text: "iPhone app"
    assert_select ".jn-label", text: /United States/
    assert_select ".jn-label", text: "/scripture/john-3-16"
    assert_select ".jn-table td a", text: /@from_fb/
    # Search as you type, filters, and bars that filter the members list.
    assert_select "[data-controller='joins-filter'] input[type=search][data-joins-filter-target=query]"
    assert_select "select[data-key=country] option", text: /United States/
    assert_select "select[data-key=channel] option", text: /Facebook/
    assert_select "select[data-key=platform] option", text: /iPhone app/
    assert_select "button.jn-bar[data-key=country][data-value*='United States']"
    assert_select "tr[data-joins-filter-target=row][data-channel=Facebook][data-search*=from_fb]"
    assert_select ".jn-stat", 4

    sign_out @admin
    sign_in member("plain_member")
    get admin_joins_path
    assert_response :redirect
  end
end
