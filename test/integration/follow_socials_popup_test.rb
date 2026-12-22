# frozen_string_literal: true

require "test_helper"

# Once, members who joined before the Facebook and Instagram launch are asked
# to follow Brethreign there. Newer members aren't.
class FollowSocialsPopupTest < ActionDispatch::IntegrationTest
  setup { ENV["AI_MODERATION_STUB"] = "1" }
  teardown { ENV.delete("AI_MODERATION_STUB") }

  def member(name, joined:)
    create_member(name).tap { |user| user.update_columns(created_at: joined) }
  end

  test "an existing member sees it once, with both links" do
    user = member("fs_old", joined: 3.months.ago)
    sign_in user
    get feed_path
    assert_select "[data-testid=follow-socials]" do
      assert_select "a[data-testid=follow-facebook][href=?][target=_blank]", "https://www.facebook.com/profile.php?id=61597028829680"
      assert_select "a[data-testid=follow-instagram][href=?]", "https://www.instagram.com/brethreign_hq/", text: /@brethreign_hq/
      assert_select "a[data-testid=follow-x][href=?]", "https://x.com/_Brethreign_"
      assert_select "a[data-testid=follow-linkedin][href=?]", "https://www.linkedin.com/company/brethreign/"
    end

    user.dismiss_card!(CelebrationsHelper::FOLLOW_SOCIALS_KEY)
    get feed_path
    assert_select "[data-testid=follow-socials]", count: 0
  end

  test "new members don't get it" do
    sign_in member("fs_new", joined: 1.minute.ago)
    get feed_path
    assert_select "[data-testid=follow-socials]", count: 0
  end
end
