# frozen_string_literal: true

require "test_helper"

# The feed's motion layer (liquid_feed_controller.js) sits on its <main>, and
# its stylesheet is in the bundle every page loads.
class LiquidFeedTest < ActionDispatch::IntegrationTest
  setup { ENV["AI_MODERATION_STUB"] = "1" }
  teardown { ENV.delete("AI_MODERATION_STUB") }

  test "the feed carries the liquid motion layer" do
    sign_in create_member("lf_reader")
    get feed_path
    assert_response :success
    assert_select "main.eg-main[data-controller~=liquid-feed] .eg-stream"
    assert_select "link[href*='app_bundle']"
    bundles = JSON.parse(Rails.root.join("config/css_bundles.json").read)
    assert_includes bundles["app_bundle"], "liquid_feed"
  end

  test "a profile's breaths get the same motion, without pull to refresh" do
    reader = create_member("lf_profile_reader")
    author = create_member("lf_profile_author")
    author.posts.create!(title: "A quiet morning", content: "<div>Grateful for a quiet morning.</div>", status: :published, published_at: Time.current)
    sign_in reader
    get user_path(author.username)
    assert_response :success
    assert_select ".lf-list[data-controller~=liquid-feed][data-liquid-feed-pull-value=false] > article.eg-post"
  end
end
