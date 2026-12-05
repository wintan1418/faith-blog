# frozen_string_literal: true

require "application_system_test_case"

# A profile shows Follow twice (the sticky bar and the hero). Tapping the hero's
# button used to update only the hidden bar copy, so it looked like nothing
# happened. Every copy now changes together.
class ProfileFollowTest < ApplicationSystemTestCase
  include Warden::Test::Helpers

  test "following from the profile changes the button you tapped, and back" do
    fan = create_member("follow_fan", welcomed_at: Time.current, tour_completed_at: Time.current, onboarding_dismissed_at: Time.current)
    star = create_member("follow_star")
    login_as fan, scope: :user
    visit user_path(star.username)

    within(".profile-actions") { click_button "Follow" }
    within(".profile-actions") { assert_button "Following" }
    assert fan.reload.following?(star)
    assert_no_text "Content missing"

    within(".profile-actions") { click_button "Following" }
    within(".profile-actions") { assert_button "Follow" }
    assert_not fan.reload.following?(star)
  ensure
    Warden.test_reset!
  end
end
