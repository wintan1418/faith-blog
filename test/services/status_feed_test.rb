# frozen_string_literal: true

require "test_helper"

class StatusFeedTest < ActiveSupport::TestCase
  setup do
    @me = create_member("sf_me")
    @ada = create_member("sf_ada")
    @ben = create_member("sf_ben")
    @cam = create_member("sf_cam")
    [ @ada, @ben, @cam ].each { |u| Follow.create!(follower: @me, following: u) }
  end

  def post_status(user, at:)
    travel_to(at) { user.statuses.create!(kind: :text, body: "Hi from #{user.username}", background: "mint") }
  end

  test "your own first, then unseen newest first, then seen; muted people left out" do
    mine = post_status(@me, at: 3.hours.ago)
    post_status(@ada, at: 2.hours.ago)
    ben = post_status(@ben, at: 1.hour.ago)
    post_status(@cam, at: 30.minutes.ago)
    StatusView.create!(status: ben, viewer: @me)
    StatusMute.create!(user: @me, muted: @cam)

    feed = StatusFeed.new(@me)
    assert_equal %w[sf_me sf_ada sf_ben], feed.authors.map(&:username)
    assert_equal [ false, true, false ], feed.authors.map(&:unseen)
    assert_equal mine, feed.mine.statuses.first
  end

  test "opening someone plays them, then the rest of the strip, never your own" do
    post_status(@me, at: 3.hours.ago)
    post_status(@ada, at: 2.hours.ago)
    post_status(@ben, at: 1.hour.ago)

    feed = StatusFeed.new(@me)
    assert_equal %w[sf_ada sf_ben], feed.queue_from("sf_ada").map(&:username)
    assert_equal %w[sf_me], feed.queue_from("sf_me").map(&:username)
    assert_empty feed.queue_from("nobody")
  end
end
