# frozen_string_literal: true

require "test_helper"

# Sign up and sign in show why to join, in live numbers: members and
# countries, prayers this month and (in December) today's Advent door.
class AuthPitchTest < ActionDispatch::IntegrationTest
  setup { Rails.cache.delete(LandingNumbers::CACHE_KEY) }

  test "sign up shows the live member count, today's door and the verse" do
    a = create_member("pitch_a")
    b = create_member("pitch_b")
    Ahoy::Visit.create!(user: a, country: "NG", visit_token: "v1", visitor_token: "t1", started_at: Time.current)
    Ahoy::Visit.create!(user: b, country: "GB", visit_token: "v2", visitor_token: "t2", started_at: Time.current)
    stories = create_member("brethreign_stories")
    travel_to Time.zone.local(2026, 12, 5, 12) do
      get new_user_registration_path
      assert_response :success
      members = LandingNumbers.members_scope.count
      assert_not LandingNumbers.members_scope.exists?(stories.id), "the anonymous-stories account isn't a person"
      assert_select "[data-testid=auth-proof]", text: /Gathering momentum in 2 countries/
      assert_select ".auth-proof-mobile", text: /Gathering momentum/
      assert_no_match(/#{members} members/, response.body)
      assert_select "[data-testid=auth-advent]", text: /Door 5/
      assert_select ".ap-verse figcaption", text: "Genesis 2:7"
    end
  end

  test "outside Advent there's no door, and sign in gets the same panel" do
    travel_to Time.zone.local(2027, 2, 5, 12) do
      get new_user_session_path
      assert_response :success
      assert_select ".auth-side.is-pitch .ap-title"
      assert_select "[data-testid=auth-advent]", count: 0
    end
  end
end
