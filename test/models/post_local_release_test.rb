# frozen_string_literal: true

require "test_helper"

# A breath that opens at each member's own midnight (Post::LocalRelease), and
# a breath's video (Post#reel, super admins only).
class PostLocalReleaseTest < ActionDispatch::IntegrationTest
  setup do
    @founder = create_member("plr_founder", role: :super_admin)
    @tokyo = create_member("plr_tokyo", time_zone: "Asia/Tokyo")
    @lagos = create_member("plr_lagos", time_zone: "Africa/Lagos")
    [ @tokyo, @lagos ].each(&:mark_email_verified!)
    @release_on = Date.new(2027, 1, 1)
    @post = @founder.posts.create!(title: "Happy New Year", content: "A new year, the same faithful God.", kind: :breath,
                                   status: :scheduled, release_on: @release_on,
                                   scheduled_for: Post::LocalRelease.publish_everywhere_at(@release_on))
  end

  # 31 Dec 2026, 18:00 UTC: past midnight in Tokyo, 7pm in Lagos.
  def new_year_in_tokyo(&) = travel_to(Time.utc(2026, 12, 31, 18), &)

  test "it publishes for everyone once the last time zone reaches the day" do
    assert_equal Time.utc(2027, 1, 1, 12), @post.scheduled_for
  end

  test "a member sees it from their own midnight, not before" do
    new_year_in_tokyo do
      assert @post.local_release.open_for?(@tokyo)
      assert_not @post.local_release.open_for?(@lagos)
      assert_not @post.visible_to?(nil), "guests go by the site's zone"

      sign_in @tokyo
      get feed_path
      assert_select ".fc-pinned-card", /Happy New Year/
      get post_path(@post)
      assert_response :success
      sign_out @tokyo

      sign_in @lagos
      get feed_path
      assert_select ".fc-pinned-card", text: /Happy New Year/, count: 0
      get post_path(@post)
      assert_response :not_found
    end
  end

  test "it stays out of profiles until it publishes for everyone" do
    new_year_in_tokyo { assert_not Post.published.exists?(@post.id) }
  end

  test "only a super admin can put a video on a breath" do
    reel = @founder.reels.new(caption: "New Year")
    reel.save!(validate: false)
    member_post = @lagos.posts.new(title: "Mine", content: "Hello", kind: :breath, status: :published, reel: reel)
    assert_not member_post.valid?
    assert_includes member_post.errors[:reel].join, "super admin"

    @post.update!(reel: reel)
    assert_equal reel, @post.reload.reel
  end
end
