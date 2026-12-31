# frozen_string_literal: true

require "test_helper"

# The gentle streak is private: on your own feed and profile only.
class GentleStreakDisplayTest < ActionDispatch::IntegrationTest
  setup do
    ENV["AI_MODERATION_STUB"] = "1"
    @me = create_member("gsd_me")
    @other = create_member("gsd_other")
    Post.create!(user: @me, title: "", content: "Grateful for my people today", status: :published,
                 moderation_status: :approved, published_at: 1.hour.ago)
  end
  teardown { ENV.delete("AI_MODERATION_STUB") }

  test "you see your streak on your feed and your profile" do
    sign_in @me
    get feed_path
    assert_select "[data-testid=gentle-streak] .gst-title", text: "1 day"
    assert_select "[data-testid=gentle-streak] .gst-private", text: /Only you see this/
    get user_path(@me.username, tab: "about") # "Just for you" on your About tab
    assert_select ".gst.is-profile .gst-title", text: "1 day"
  end

  test "nobody else sees it" do
    sign_in @other
    get user_path(@me.username)
    assert_select ".gst", count: 0
    sign_out @other
    get user_path(@me.username)
    assert_select ".gst", count: 0
  end

  test "no card before there's a day to show" do
    sign_in @other
    get feed_path
    assert_select ".gst", count: 0
  end
end
