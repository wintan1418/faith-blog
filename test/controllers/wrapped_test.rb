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

  test "the story opens and ends on the share card, and the feed card stays until closed" do
    sign_in @user
    get wrapped_path
    assert_response :success
    assert_select ".yr-slide[aria-label='Breathe']"
    assert_select ".yr-slide[aria-label='Your card'] .yr-card"
    assert_select ".yr-choice", 3
    assert_not @user.reload.card_dismissed?(Wrapped::CARD_KEY)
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
  test "the card carries a public link that opens for anyone" do
    sign_in @user
    get wrapped_path
    card = JSON.parse(css_select(".yr-page").first["data-year-recap-card-value"])
    assert_match %r{/year-one/}, card["link"]
    assert_includes card["share_text"], card["link"]

    sign_out @user
    get URI(card["link"]).path
    assert_response :success
    assert_select "[data-testid=year-one-share]"
    assert_select "h1", /year on Brethreign/
    assert_select "a", "Join Brethreign free"
  end

  test "a made-up Year One link is not found" do
    get year_one_share_path("not-a-real-token")
    assert_response :not_found
  end
end
