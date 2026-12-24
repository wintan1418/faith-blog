# frozen_string_literal: true

require "application_system_test_case"

# The reply box under a breath stayed two lines tall however much you wrote,
# so a longer reply scrolled inside a tiny box. It now grows as you type.
class ReplyBoxGrowsTest < ApplicationSystemTestCase
  include Warden::Test::Helpers

  driven_by :selenium, using: :headless_chrome, screen_size: [ 390, 844 ]

  setup do
    ENV["AI_MODERATION_STUB"] = "1"
    @me = create_member("rg_viewer", welcomed_at: Time.current, seen_release_id: Announcement.maximum(:id).to_i,
                                     tour_completed_at: Time.current, onboarding_dismissed_at: Time.current)
    author = create_member("rg_author")
    Follow.create!(follower: @me, following: author)
    room = Room.create!(name: "Grow Room", description: "x", room_type: :general, is_public: true)
    @post = Post.create!(user: author, room: room, title: "Grace", content: "Grace and peace " * 20,
                         status: :published, moderation_status: :approved, allow_comments: true,
                         published_at: 2.hours.ago, created_at: 2.hours.ago)
    login_as @me, scope: :user
  end

  teardown { Warden.test_reset! }

  test "the reply box grows with a long reply" do
    visit feed_path
    frame = ActionView::RecordIdentifier.dom_id(@post, :thread)
    find("[data-thread-toggle-frame-value='#{frame}']", match: :first).click
    box = find("turbo-frame##{frame} textarea.fc-inline-reply-input")
    before = box.evaluate_script("this.offsetHeight")
    box.send_keys("Praying with you today. " * 12)
    grown = box.evaluate_script("this.offsetHeight")
    assert_operator grown, :>, before + 40, "the reply box did not grow (#{before}px to #{grown}px)"
    assert_equal box.evaluate_script("this.scrollHeight"), box.evaluate_script("this.clientHeight"),
                 "the whole reply should show without scrolling inside the box"
  end
end
