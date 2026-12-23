# frozen_string_literal: true

require "test_helper"

# People by country: who sees a member's country, who is listed in a country,
# and the country following the city or a typed country.
class PeopleCountryTest < ActiveSupport::TestCase
  setup do
    @ada = create_member("pc_ada")
    @ben = create_member("pc_ben")
    @cy = create_member("pc_cy")
    @ada.profile.update!(country_code: "US")
  end

  test "flags and names" do
    assert_equal "🇺🇸", CountryNames.flag("US")
    assert_equal "🇳🇬", CountryNames.flag("ng")
    assert_equal "United Kingdom", CountryNames.name("GB")
    assert_equal "the United States", CountryNames.in_sentence("US")
    assert_equal "Nigeria", CountryNames.in_sentence("NG")
    assert_equal "AU", CountryNames.code_for("australia")
    assert_equal "US", CountryNames.code_for("USA")
    assert_nil CountryNames.code_for("Remote")
  end

  test "shown to everyone by default" do
    assert @ada.profile.country_visible_to?(@ben)
    assert @ada.profile.country_visible_to?(nil)
  end

  test "connections only: connections see it, others don't, the member always does" do
    @ada.profile.update!(city_visibility: :connections)
    [ @ada, @ben ].each do |member|
      member.brethren_card.update!(church_or_assembly: "Grace Assembly", bio: "A short profile for these tests.",
                                   occupation: "Builder", whatsapp_number: "+2348012345678", email: member.email)
    end
    ConnectionRequest.create!(sender: @ada, receiver: @ben, status: :accepted)

    assert @ada.profile.country_visible_to?(@ben)
    assert_not @ada.profile.country_visible_to?(@cy)
    assert_not @ada.profile.country_visible_to?(nil)
    assert @ada.profile.country_visible_to?(@ada)
  end

  test "only me hides it from everyone else" do
    @ada.profile.update!(city_visibility: :only_me)

    assert_not @ada.profile.country_visible_to?(@ben)
    assert @ada.profile.country_visible_to?(@ada)
  end

  test "no country set: nothing to show" do
    assert_not @ben.profile.country_visible_to?(@ada)
  end

  test "country lists: shown to everyone and adults only" do
    @ben.profile.update!(country_code: "US", city_visibility: :connections)
    @cy.profile.update!(country_code: "US", birth_year: Date.current.year - 15)
    listed = Profile.listed_in_country("us").pluck(:user_id)

    assert_includes listed, @ada.id
    assert_not_includes listed, @ben.id
    assert_not_includes listed, @cy.id
  end

  test "members without a country are listed under the one they sign in from" do
    @ben.profile.update_column(:signin_country, "US")
    @cy.profile.update_columns(signin_country: "US", city_visibility: Profile.city_visibilities[:only_me])
    listed = Profile.listed_in_country("US").pluck(:user_id)

    assert_includes listed, @ben.id
    assert_not_includes listed, @cy.id, "only me stays out of every list"
    assert_not @ben.profile.country_visible_to?(@cy), "no flag until they set or confirm it"
  end

  test "a country they set wins over where they sign in from" do
    @ada.profile.update_column(:signin_country, "NG")

    assert_includes Profile.listed_in_country("US").pluck(:user_id), @ada.id
    assert_not_includes Profile.listed_in_country("NG").pluck(:user_id), @ada.id
  end

  test "sign-in country comes from recent visits" do
    3.times { Ahoy::Visit.create!(user: @ben, country: "US", started_at: Time.current, visit_token: SecureRandom.hex, visitor_token: SecureRandom.hex) }
    Ahoy::Visit.create!(user: @ben, country: "Nigeria", started_at: Time.current, visit_token: SecureRandom.hex, visitor_token: SecureRandom.hex)

    assert_equal "US", SigninCountry.guess(@ben)
    assert SigninCountry.refresh!(@ben)
    assert_equal "US", @ben.profile.reload.signin_country
  end

  test "a country typed as the location sets the country" do
    @ben.profile.update!(location: "Australia")

    assert_equal "AU", @ben.profile.reload.country_code
  end

  test "an unknown country code is refused" do
    assert_not @ben.profile.update(country_code: "ZZ")
  end

  test "the feed asks until answered or put off" do
    assert @ben.profile.ask_country?
    @ben.profile.update!(country_prompt_hidden_until: 30.days.from_now)
    assert_not @ben.profile.ask_country?
    assert_not @ada.profile.ask_country?
  end
end
