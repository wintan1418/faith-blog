# frozen_string_literal: true

require "test_helper"

# The feed card "Add your city": who sees it, saving a city, Not now.
class CityPromptTest < ActionDispatch::IntegrationTest
  setup do
    @me = create_member("cyp_me", welcomed_at: Time.current, tour_completed_at: Time.current, onboarding_dismissed_at: 1.day.ago,
                                  created_at: 30.days.ago)
    @me.profile.update_columns(country_code: "US", city_id: nil, location: nil)
    @city = City.create!(geonames_id: 9_300_001, name: "Atlanta", country_code: "US", country_name: "United States",
                         admin1_code: "GA", admin1_name: "Georgia", lat: 33.75, lng: -84.39, population: 500_000)
    sign_in @me
  end

  test "a member with no city sees the card" do
    get feed_path
    assert_select "[data-testid=city-prompt] .pc-ask-q", text: /Add your city/
    assert_select "[data-testid=city-prompt] input[name='profile[city_id]']"
  end

  test "not with a city, and not after Not now" do
    @me.profile.update_columns(city_id: @city.id)
    get feed_path
    assert_select "[data-testid=city-prompt]", 0

    @me.profile.update_columns(city_id: nil, city_prompt_hidden_until: 10.days.from_now)
    get feed_path
    assert_select "[data-testid=city-prompt]", 0
  end

  test "not beside the country card" do
    @me.profile.update_columns(country_code: nil)
    get feed_path, headers: { "CF-IPCountry" => "GB" }
    assert_select "[data-testid=country-prompt]"
    assert_select "[data-testid=city-prompt]", 0
  end

  test "saving a city sets the place, the country and the zone" do
    patch my_city_path, params: { profile: { city_id: @city.id, location: "Atlanta" } }, as: :turbo_stream
    assert_response :success
    assert_match(/Your card now shows Atlanta, United States/, response.body)
    profile = @me.profile.reload
    assert_equal @city.id, profile.city_id
    assert_equal "US", profile.country_code
    assert_equal "America/New_York", @me.reload.local_zone.tzinfo.identifier
  end

  test "a typed place we can't find keeps the card with a note" do
    patch my_city_path, params: { profile: { city_id: "", location: "Nowhereville Zz" } }, as: :turbo_stream
    assert_response :success
    assert_match(/Pick your city from the list/, response.body)
    assert_nil @me.profile.reload.city_id
  end

  test "Not now hides it for 30 days, and Undo brings it back" do
    post later_my_city_path, as: :turbo_stream
    assert_match(/ask again in 30 days/, response.body)
    assert_in_delta 30.days.from_now, @me.profile.reload.city_prompt_hidden_until, 1.minute

    delete undo_later_my_city_path, as: :turbo_stream
    assert_nil @me.profile.reload.city_prompt_hidden_until
    assert_match(/Add your city/, response.body)
  end

  test "guests are sent to sign in" do
    sign_out @me
    patch my_city_path, params: { profile: { city_id: @city.id } }
    assert_nil @me.profile.reload.city_id
  end
end
