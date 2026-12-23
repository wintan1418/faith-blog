# frozen_string_literal: true

require "test_helper"

# People by country on the site: the chips and filter on People, fellow
# countrymen, the flag beside a member's place, and the feed card.
class PeopleCountryFlowTest < ActionDispatch::IntegrationTest
  setup do
    @me = create_member("pcf_me", welcomed_at: Time.current, tour_completed_at: Time.current, onboarding_dismissed_at: Time.current)
    @us = create_member("pcf_us")
    @us.profile.update!(country_code: "US", bio: "Designer in Atlanta")
    @ng = create_member("pcf_ng")
    @ng.profile.update!(country_code: "NG")
    @hidden = create_member("pcf_hidden")
    @hidden.profile.update!(country_code: "US", city_visibility: :only_me)
    sign_in @me
  end

  test "filtering People by a country lists only people shown there" do
    get people_path(country: "US")
    assert_response :success
    assert_select ".pc-heading", text: /People from the United States/
    assert_select ".fc-people-name", text: @us.display_name
    assert_select ".fc-people-name", text: @ng.display_name, count: 0
    assert_select ".fc-people-name", text: @hidden.display_name, count: 0
  end

  test "chips and the More sheet never show member counts" do
    get people_path
    assert_select ".pc-chip", minimum: 3
    css_select(".pc-chip, .pc-sheet-row").each { |chip| assert_no_match(/\d/, chip.text, "a chip shows a number: #{chip.text.squish}") }
    assert_select ".pc-sheet-row", minimum: 200
  end

  test "the viewer's own country comes first and fellow countrymen get a row" do
    @me.profile.update!(country_code: "US")
    get people_path
    assert_select ".pc-chip:nth-of-type(2)", text: /Your country/
    assert_select ".pc-mates-title", text: /People from the United States/
    assert_select ".pc-mate-name", text: @us.display_name
    assert_select ".pc-mate .fc-connect-slot"
  end

  test "a country with nobody shown invites without numbers" do
    get people_path(country: "IS")
    assert_select ".pc-empty-title", text: "Be one of the first here"
  end

  test "the flag shows beside a member's place" do
    @us.profile.update!(location: "", city_id: nil)
    get people_path(country: "US")
    assert_select ".fc-people-meta", text: /🇺🇸 United States/
  end

  test "the feed asks with the country they sign in from, and Yes saves it" do
    Ahoy::Visit.create!(user: @me, visit_token: SecureRandom.hex(8), visitor_token: SecureRandom.hex(8), country: "US", started_at: 1.hour.ago)
    get feed_path
    assert_select "[data-testid=country-prompt] .pc-ask-q", text: /Are you in the United States\?/
    assert_nil @me.profile.reload.country_code

    patch my_country_path(country: "US"), as: :turbo_stream
    assert_response :success
    assert_equal "US", @me.profile.reload.country_code
    assert_match(/Your profile now shows United States/, response.body)

    get feed_path
    assert_select "[data-testid=country-prompt]", 0
  end

  test "Change picks another country, Not now waits, Undo asks again" do
    patch my_country_path(country: "GB"), as: :turbo_stream
    assert_equal "GB", @me.profile.reload.country_code

    other = create_member("pcf_later", welcomed_at: Time.current, tour_completed_at: Time.current, onboarding_dismissed_at: Time.current)
    sign_in other
    post later_my_country_path(guess: "NG"), as: :turbo_stream
    assert_match(/ask again in 30 days/, response.body)
    assert_not other.profile.reload.ask_country?

    delete undo_later_my_country_path(guess: "NG"), as: :turbo_stream
    assert other.profile.reload.ask_country?
    assert_match(/Are you in Nigeria\?/, response.body)
  end

  test "a made-up country is refused" do
    patch my_country_path(country: "ZZ"), as: :turbo_stream
    assert_response :unprocessable_entity
    assert_nil @me.profile.reload.country_code
  end

  test "settings can set the country" do
    patch settings_profile_path, params: { profile: { country_code: "ca" } }
    assert_equal "CA", @me.profile.reload.country_code
  end
end
