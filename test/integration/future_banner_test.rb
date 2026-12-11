# frozen_string_literal: true

require "test_helper"

# Signed-in members land on the feed, not the landing page, so the feed carries
# a dismissible banner and a rail link to the Brethreign Tomorrow tour (/future).
class FutureBannerTest < ActionDispatch::IntegrationTest
  setup do
    @member = create_member("future_banner_member", created_at: 30.days.ago)
    # Nothing else asking for attention: email verified, and the hello card closed.
    @member.mark_email_verified!
    @member.dismiss_card!(FeedController::FIRST_BREATH_CARD_KEY)
  end

  test "the feed links to the tour until the member closes the banner" do
    sign_in @member
    get feed_path
    assert_response :success
    assert_select "[data-testid=future-banner-link][href=?]", future_path
    assert_select "a.fc-rail-link[href=?]", future_path

    assert @member.dismiss_card!("future-tour-2026")
    get feed_path
    assert_select "[data-testid=future-banner]", false
    assert_select "a.fc-rail-link[href=?]", future_path
  end

  test "the dismissal key is accepted by the dismissals endpoint" do
    sign_in @member
    post dismissals_path, params: { key: "future-tour-2026" }
    assert_response :no_content
    assert @member.reload.card_dismissed?("future-tour-2026")
  end
end
