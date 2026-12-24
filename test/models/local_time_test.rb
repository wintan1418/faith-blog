# frozen_string_literal: true

require "test_helper"

# Local time: where a member's zone comes from, and who may see it.
class LocalTimeTest < ActiveSupport::TestCase
  setup do
    @ada = create_member("lt_ada")
    @ben = create_member("lt_ben")
  end

  def city(code, admin1, lng, name: "Somewhere", lat: 30.0)
    @city_id = (@city_id || 9_100_000) + 1
    City.create!(geonames_id: @city_id, name: name, country_code: code, country_name: CountryNames.name(code) || code,
                 admin1_code: admin1, admin1_name: admin1, lat: lat, lng: lng, population: 100_000)
  end

  def place(user, city)
    user.profile.update_columns(city_id: city.id, country_code: city.country_code)
    user.reload
  end

  # Where the zone comes from

  test "the device zone wins" do
    @ada.update!(time_zone: "Europe/London")
    @ada.profile.update!(country_code: "NG")

    assert_equal "Europe/London", @ada.reload.local_zone.tzinfo.identifier
  end

  test "a single-zone country gives its zone" do
    @ada.profile.update!(country_code: "NG")
    assert_equal "Africa/Lagos", @ada.reload.local_zone.tzinfo.identifier

    @ben.profile.update_columns(signin_country: "GB")
    assert_equal "Europe/London", @ben.reload.local_zone.tzinfo.identifier
  end

  test "a country where nearly everyone keeps one clock gives that clock" do
    { "DE" => "Europe/Berlin", "ES" => "Europe/Madrid", "PT" => "Europe/Lisbon", "EC" => "America/Guayaquil" }.each do |code, zone|
      @ada.profile.update_columns(country_code: code, city_id: nil)
      assert_equal zone, @ada.reload.local_zone.tzinfo.identifier, code
    end
  end

  test "with no country on the profile, the country the member signed in from" do
    @ada.profile.update_columns(country_code: nil, signin_country: nil, city_id: nil)
    UserDevice.create!(user: @ada, device_digest: "lt1", name: "Chrome on Android", platform: "web", location: "Nigeria")
    assert_equal "Africa/Lagos", @ada.reload.local_zone.tzinfo.identifier

    UserDevice.create!(user: @ben, device_digest: "lt2", name: "Safari on iPhone", platform: "web", location: "United States")
    assert_nil @ben.reload.local_zone, "the US has several zones"
  end

  test "a country with several zones gives nothing without a city" do
    %w[US CA BR MX RU ID AU].each do |code|
      @ada.profile.update_columns(country_code: code, city_id: nil)
      assert_nil @ada.reload.local_zone, "#{code} should not guess"
    end
  end

  test "a city in a one-zone state gives the state's zone" do
    place(@ada, city("US", "GA", -84.4, name: "Atlanta"))
    assert_equal "America/New_York", @ada.local_zone.tzinfo.identifier

    place(@ben, city("AU", "08", 115.9, name: "Perth"))
    assert_equal "Australia/Perth", @ben.local_zone.tzinfo.identifier
  end

  test "a split state uses the side of the line, and nothing near it" do
    place(@ada, city("US", "TX", -95.4, name: "Houston"))
    assert_equal "America/Chicago", @ada.local_zone.tzinfo.identifier

    place(@ada, city("US", "TX", -106.4, name: "El Paso"))
    assert_equal "America/Denver", @ada.local_zone.tzinfo.identifier

    place(@ada, city("US", "TX", -104.7, name: "Near the line"))
    assert_nil @ada.local_zone
  end

  test "a state that is one zone apart from a corner uses the corner rule" do
    place(@ada, city("US", "IN", -86.16, name: "Indianapolis", lat: 39.77))
    assert_equal "America/Indiana/Indianapolis", @ada.local_zone.tzinfo.identifier

    place(@ada, city("US", "IN", -87.41, name: "Terre Haute", lat: 39.47))
    assert_equal "America/Indiana/Indianapolis", @ada.local_zone.tzinfo.identifier

    place(@ada, city("US", "IN", -87.35, name: "Gary", lat: 41.59))
    assert_equal "America/Chicago", @ada.local_zone.tzinfo.identifier

    place(@ada, city("US", "IN", -87.57, name: "Evansville", lat: 37.97))
    assert_equal "America/Chicago", @ada.local_zone.tzinfo.identifier

    place(@ada, city("US", "MI", -83.05, name: "Detroit", lat: 42.33))
    assert_equal "America/Detroit", @ada.local_zone.tzinfo.identifier
  end

  test "a city where we can't be sure gives nothing" do
    place(@ada, city("BR", "27", -46.6, name: "Sao Paulo"))
    assert_nil @ada.local_zone
  end

  # The device report

  test "saves a reported zone only when it changed and is real" do
    assert @ada.report_time_zone!("America/Chicago")
    assert_equal "America/Chicago", @ada.reload.time_zone

    assert_not @ada.report_time_zone!("America/Chicago")
    assert_not @ada.report_time_zone!("Mars/Olympus")
    assert_not @ada.report_time_zone!("")
    assert_equal "America/Chicago", @ada.reload.time_zone
  end

  test "a zone fixed by hand is not overwritten by the device" do
    @ada.update!(time_zone: "Africa/Lagos", time_zone_auto: false)

    assert_not @ada.report_time_zone!("Europe/Paris")
    assert_equal "Africa/Lagos", @ada.reload.time_zone
  end

  test "rejects unknown zones" do
    @ada.time_zone = "Not/AZone"
    assert_not @ada.valid?
  end

  # Night

  test "night is 10 pm to 7 am their time" do
    @ada.update!(time_zone: "Africa/Lagos")
    zone = ActiveSupport::TimeZone["Africa/Lagos"]

    assert @ada.local_night?(zone.local(2026, 12, 24, 22, 0))
    assert @ada.local_night?(zone.local(2026, 12, 24, 3, 0))
    assert @ada.local_night?(zone.local(2026, 12, 24, 6, 59))
    assert_not @ada.local_night?(zone.local(2026, 12, 24, 7, 0))
    assert_not @ada.local_night?(zone.local(2026, 12, 24, 21, 59))
  end

  # Who may see it

  test "by default every signed-in member sees it, guests don't" do
    assert @ada.local_time_for_everyone?
    assert @ada.local_time_visible_to?(@ben)
    assert_not @ada.local_time_visible_to?(nil)
    assert @ada.local_time_visible_to?(@ada)
  end

  test "people I know: strangers don't see it" do
    @ada.update!(local_time_visibility: :people_i_know)
    assert_not @ada.local_time_visible_to?(@ben)
    assert_not @ada.local_time_visible_to?(nil)
  end

  test "people I follow see it, people who follow me don't" do
    @ada.update!(local_time_visibility: :people_i_know)
    Follow.create!(follower: @ben, following: @ada)
    assert_not @ada.local_time_visible_to?(@ben), "following someone doesn't reveal their time"

    Follow.create!(follower: @ada, following: @ben)
    assert @ada.local_time_visible_to?(@ben)
  end

  test "people I have messaged see it, people who only messaged me don't" do
    @ada.update!(local_time_visibility: :people_i_know)
    conversation = Conversation.find_or_create_between!(@ada, @ben)
    conversation.messages.create!(sender: @ben, body: "Hi Ada")
    assert_not @ada.local_time_visible_to?(@ben)

    conversation.messages.create!(sender: @ada, body: "Hi Ben")
    assert @ada.local_time_visible_to?(@ben)
  end

  test "connections see it" do
    @ada.update!(local_time_visibility: :people_i_know)
    ConnectionRequest.new(sender: @ben, receiver: @ada, status: :accepted).save!(validate: false)
    assert @ada.local_time_visible_to?(@ben)
  end

  test "everyone means signed-in members, not guests" do
    @ada.update!(local_time_visibility: :everyone)
    assert @ada.local_time_visible_to?(@ben)
    assert_not @ada.local_time_visible_to?(nil)
  end

  test "nobody hides it even from people I know" do
    Follow.create!(follower: @ada, following: @ben)
    @ada.update!(local_time_visibility: :nobody)
    assert_not @ada.local_time_visible_to?(@ben)
    assert @ada.local_time_visible_to?(@ada)
  end

  test "a block either way hides it" do
    @ada.update!(local_time_visibility: :everyone)
    MessageBlock.create!(blocker: @ada, blocked: @ben)
    assert_not @ada.local_time_visible_to?(@ben)

    MessageBlock.where(blocker: @ada).delete_all
    MessageBlock.create!(blocker: @ben, blocked: @ada)
    assert_not @ada.local_time_visible_to?(@ben.reload)
  end
end
