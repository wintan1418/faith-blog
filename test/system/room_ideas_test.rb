# frozen_string_literal: true

require "application_system_test_case"

# Rooms on a phone: voting for a suggested Room updates in place, and a
# Room's host picks a champion from the members who did the most.
class RoomIdeasSystemTest < ApplicationSystemTestCase
  include Warden::Test::Helpers

  driven_by :selenium, using: :headless_chrome, screen_size: [ 390, 844 ], options: { name: :room_ideas_chrome }

  setup do
    ENV["AI_MODERATION_STUB"] = "1"
    seen = { welcomed_at: Time.current, seen_release_id: Announcement.maximum(:id).to_i,
             tour_completed_at: Time.current, onboarding_dismissed_at: Time.current }
    @me = create_member("ri_me", **seen)
    @helper = create_member("ri_helper", **seen)
    @room = Room.create!(name: "Career Talk", description: "Work and calling", room_type: :general, is_public: true)
    @room.room_memberships.create!(user: @me, role: :moderator)
    @room.room_memberships.create!(user: @helper)
    @idea = RoomIdea.create!(user: @helper, name: "Remote jobs", description: "Work from anywhere")
    @idea.votes.create!(user: @helper)
    login_as @me, scope: :user
  end

  teardown { Warden.test_reset! }

  test "voting for an idea updates its count in place" do
    visit rooms_path
    within("##{ActionView::RecordIdentifier.dom_id(@idea)}") do
      find("[data-testid='room-idea-vote']").click
      assert_selector ".rmi-vote.is-voted", text: "2"
      find("[data-testid='room-idea-vote']").click
      assert_selector ".rmi-vote:not(.is-voted)", text: "1"
    end
    assert_current_path rooms_path
  end

  test "suggesting a Room" do
    visit rooms_path
    find("summary.rmi-new-btn").click
    fill_in "room_idea_name", with: "Parents who code"
    submit = find("input.rmi-submit")
    # Clear of the glass bar, as a thumb would scroll it (instantly: the page scrolls smoothly).
    execute_script("arguments[0].scrollIntoView({ block: 'center', behavior: 'instant' })", submit)
    submit.click
    assert_selector ".rmi-idea-name", text: "Parents who code"
  end

  test "a host picks a champion" do
    post = Post.create!(user: @helper, room: @room, title: "Interview tips", content: "Three things that worked",
                        status: :published, moderation_status: :approved, published_at: 1.hour.ago)
    Comment.create!(post: post, user: @helper, content: "And one more")
    visit room_path(@room)
    find("summary.rmc-choose-btn").click
    find(".rmc-suggest-btn", text: "ri_helper").click
    assert_selector ".rmc-person .rmc-name", text: "ri_helper"
    assert_selector ".fc-breath-head-author .rmc-flair", text: "★ Champion"
  end
end
