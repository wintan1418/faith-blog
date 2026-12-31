# frozen_string_literal: true

require "test_helper"

class WrappedTest < ActionDispatch::IntegrationTest
  setup do
    @user = User.create!(username: "wrapper", email: "wrapper@example.com", password: "Pw-#{SecureRandom.hex(8)}")
    @user.mark_email_verified!
  end

  test "members only" do
    get wrapped_path
    assert_redirected_to new_user_session_path
  end

  test "the story opens, ends on the share card and closes the feed card" do
    sign_in @user
    get wrapped_path
    assert_response :success
    assert_select ".yr-slide[aria-label='Breathe']"
    assert_select ".yr-slide[aria-label='Your card'] .yr-card"
    assert_select ".yr-choice", 3
    assert @user.reload.card_dismissed?(Wrapped::CARD_KEY)
  end

  test "the feed invites them from the 31st through January" do
    sign_in @user
    travel_to Time.zone.local(2026, 12, 31, 12) do
      get feed_path
      assert_select "[data-testid=wrapped-feed-card]"
    end
    travel_to Time.zone.local(2027, 2, 1, 12) do
      get feed_path
      assert_select "[data-testid=wrapped-feed-card]", 0
    end
  end

  test "sharing without a picture is refused with a message" do
    sign_in @user
    post wrapped_status_path, as: :json
    assert_response :unprocessable_entity
    assert_match "Couldn't draw", response.parsed_body["error"]
  end
end
