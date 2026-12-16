# frozen_string_literal: true

require "test_helper"

# Signed-out visitors arriving on a shared breath, profile or Page keep a way
# in at the bottom of the screen; the "keep reading" pop-up offers Google and
# the app as well as an account.
class GuestJoinBarTest < ActionDispatch::IntegrationTest
  APP_AGENT = "Brethreign/1.0.20; Hotwire Native Android; Turbo Native Android"

  setup do
    @author = create_member("shared_author", welcomed_at: Time.current, tour_completed_at: Time.current)
    @post = Post.create!(user: @author, title: "A shared breath", content: "Something worth reading today.",
                         status: :published, published_at: 1.hour.ago)
  end

  test "a signed-out visitor on a shared breath or profile sees the join bar" do
    get post_path(@post)
    assert_select "[data-testid=guest-join-bar][data-guest-gate-allow]" do
      assert_select "a.gjb-join[href=?]", new_user_registration_path
      assert_select "a.gjb-app[href=?]", app_download_path(ref: "guest-bar-posts")
    end

    get user_path(@author.username)
    assert_select "[data-testid=guest-join-bar] a.gjb-app[href=?]", app_download_path(ref: "guest-bar-users")
  end

  test "members, the apps and other pages don't get the bar" do
    get root_path
    assert_select "[data-testid=guest-join-bar]", 0

    get post_path(@post), headers: { "User-Agent" => APP_AGENT }
    assert_select "[data-testid=guest-join-bar]", 0

    sign_in @author
    get post_path(@post)
    assert_select "[data-testid=guest-join-bar]", 0
  end

  test "the keep-reading pop-up offers the app too" do
    get post_path(@post)
    assert_select "dialog.guest-gate a.guest-gate-app[href=?]", app_download_path(ref: "guest-gate")
  end
end
