# frozen_string_literal: true

require "application_system_test_case"

# A breath can show in the feed twice: as itself and as a reshare by someone
# the viewer follows. Both copies used one thread frame id, so Comment on the
# reshared copy opened (and replied into) the other copy further down the
# feed, and the page just jumped. Each copy now has its own thread.
class ReshareReplyTest < ApplicationSystemTestCase
  include Warden::Test::Helpers

  driven_by :selenium, using: :headless_chrome, screen_size: [ 390, 844 ]

  setup do
    ENV["AI_MODERATION_STUB"] = "1"
    @me = create_member("rr_viewer", welcomed_at: Time.current, seen_release_id: Announcement.maximum(:id).to_i,
                                     tour_completed_at: Time.current, onboarding_dismissed_at: Time.current)
    author = create_member("rr_author")
    @sharer = create_member("rr_sharer")
    [ author, @sharer ].each { |u| Follow.create!(follower: @me, following: u) }
    room = Room.create!(name: "Reshare Room", description: "x", room_type: :general, is_public: true)
    @post = Post.create!(user: author, room: room, title: "Grace", content: "Grace and peace " * 20,
                         status: :published, moderation_status: :approved, allow_comments: true,
                         published_at: 2.hours.ago, created_at: 2.hours.ago)
    Reshare.create!(user: @sharer, post: @post)
    login_as @me, scope: :user
  end

  teardown { Warden.test_reset! }

  test "Comment on the reshared copy opens and replies in that copy" do
    visit feed_path
    base = ActionView::RecordIdentifier.dom_id(@post, :thread)
    reshared = "#{base}_rs#{@sharer.id}"
    assert_selector "turbo-frame##{reshared}", visible: :all
    assert_selector "turbo-frame##{base}", visible: :all

    find("[data-thread-toggle-frame-value='#{reshared}']", match: :first).click
    within("turbo-frame##{reshared}") do
      find("textarea").fill_in(with: "Amen to this")
      find("[type=submit]", match: :first).click
    end

    within("turbo-frame##{reshared}") { assert_text "Amen to this" }
    assert_equal 1, @post.comments.count
    assert_no_selector "turbo-frame##{base} textarea"
  end
end
