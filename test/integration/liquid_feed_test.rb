# frozen_string_literal: true

require "test_helper"

# The feed's motion layer (liquid_feed_controller.js) sits on its <main>, and
# its stylesheet is loaded on every page.
class LiquidFeedTest < ActionDispatch::IntegrationTest
  setup { ENV["AI_MODERATION_STUB"] = "1" }
  teardown { ENV.delete("AI_MODERATION_STUB") }

  test "the feed carries the liquid motion layer" do
    sign_in create_member("lf_reader")
    get feed_path
    assert_response :success
    assert_select "main.eg-main[data-controller~=liquid-feed] .eg-stream"
    assert_select "link[href*='liquid_feed']"
  end
end
