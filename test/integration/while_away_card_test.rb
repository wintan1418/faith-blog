# frozen_string_literal: true

require "test_helper"

# Back after a day or more: the first feed shows what happened, once.
class WhileAwayCardTest < ActionDispatch::IntegrationTest
  setup { ENV["AI_MODERATION_STUB"] = "1" }
  teardown { ENV.delete("AI_MODERATION_STUB") }

  test "the first feed after a day away lists what happened, then it's gone" do
    member = create_member("back_again_bo", last_seen_at: 2.days.ago)
    friend = create_member("friendly_fi")
    Follow.create!(follower: friend, following: member, created_at: 1.day.ago)
    sign_in member

    get feed_path
    assert_response :success
    assert_select "[data-testid=while-away] .wa-title", "While you were away"
    assert_select "[data-testid=while-away] .wa-text", "1 new follower"

    get feed_path
    assert_select "[data-testid=while-away]", 0
  end

  test "no card after a short gap, or when nothing happened" do
    sign_in create_member("regular_rae", last_seen_at: 3.hours.ago)
    get feed_path
    assert_select "[data-testid=while-away]", 0

    sign_in create_member("quiet_quin", last_seen_at: 3.days.ago)
    get feed_path
    assert_select "[data-testid=while-away]", 0
  end
end
