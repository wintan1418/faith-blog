# frozen_string_literal: true

require "test_helper"

# Product Hunt launch day: a feed banner for the 24 hours of the launch, and one
# feed post and one inbox message per member from the founder. Never "upvote".
class ProductHuntDayTest < ActionDispatch::IntegrationTest
  setup do
    @founder = User.find_by(username: "wintan") || create_member("wintan")
    @member = create_member("ph_member", created_at: 30.days.ago)
    # Verified, so the verify-email banner doesn't take the feed's one notice.
    @member.mark_email_verified!
    # ...and neither does the first-breath card.
    @member.dismiss_card!(FeedController::FIRST_BREATH_CARD_KEY)
  end

  test "the banner shows only on launch day, links straight to Product Hunt, and can be closed for good" do
    sign_in @member
    travel_to(ProductHuntDay::STARTS - 1.hour) { get feed_path; assert_select "[data-testid=ph-banner]", false }
    travel_to(ProductHuntDay::STARTS + 2.hours) do
      get feed_path
      assert_select "[data-testid=ph-banner-link][href=?]", ProductHuntDay::URL
      @member.dismiss_card!(ProductHuntDay::DISMISS_KEY)
      get feed_path
      assert_select "[data-testid=ph-banner]", false
    end
    travel_to(ProductHuntDay::ENDS + 1.minute) { get feed_path; assert_select "[data-testid=ph-banner]", false }
  end

  test "the job posts and messages once, on launch day only, without asking for upvotes" do
    travel_to(ProductHuntDay::STARTS - 1.day) { ProductHuntDayJob.perform_now }
    assert_not Post.exists?(title: ProductHuntDay::POST_TITLE)

    travel_to(ProductHuntDay::STARTS + 10.minutes) do
      assert_difference -> { Post.where(title: ProductHuntDay::POST_TITLE).count }, 1 do
        ProductHuntDayJob.perform_now
        ProductHuntDayJob.perform_now
      end
    end
    post = Post.find_by!(title: ProductHuntDay::POST_TITLE)
    assert_equal @founder, post.user
    assert_includes post.content.to_s, ProductHuntDay::URL
    message = Conversation.find_or_create_between!(@founder, @member).messages.where(sender: @founder).last
    assert_includes message.body, ProductHuntDay::URL
    [ post.content.to_plain_text, message.body ].each { |t| assert_no_match(/upvote/i, t) }
  end
end
