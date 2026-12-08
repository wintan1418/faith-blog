# frozen_string_literal: true

require "application_system_test_case"

# Signed-out web visitors can read, but a click further opens "Join Brethreign
# to keep reading" with Create account and Sign in.
class GuestGateSystemTest < ApplicationSystemTestCase
  include Warden::Test::Helpers

  setup do
    author = create_member("gate_sys_author")
    room = Room.create!(name: "Gate Sys Room", description: "x", room_type: :general, is_public: true)
    @post = Post.create!(user: author, room: room, title: "Rejoice always", content: "Grace and peace " * 20,
                         status: :published, moderation_status: :approved)
  end

  teardown { Warden.test_reset! }

  test "a click on a post opens the dialog; Esc closes it; Sign in goes to sign in" do
    visit root_path(browse: 1)
    find(".home-feed-card-body", match: :first).click

    assert_selector "dialog.guest-gate[open]", text: "Join Brethreign to keep reading"
    assert_current_path root_path(browse: 1)

    find("body").send_keys(:escape)
    assert_no_selector "dialog.guest-gate[open]"

    find(".home-feed-actions a", match: :first).click # like
    within("dialog.guest-gate[open]") { click_link "Sign in" }
    # The like was on the feed, so sign-in will bring them back to it.
    assert_current_path new_user_session_path(return_to: "/?browse=1")
  end

  test "Look around first and the legal links stay open" do
    visit root_path
    click_link "Look around first"
    assert_current_path root_path(browse: 1)
    assert_no_selector "dialog.guest-gate[open]"

    # The join pop-up (its own test: landing_prompt_test.rb) opens after 10s
    # or half way down the page and can sit over the footer. Snooze it so this
    # test checks only that the guest gate leaves the legal links open.
    page.execute_script("localStorage.setItem('lp:prompt-snooze-until', String(Date.now() + 86400000))")
    visit root_path
    within(".lp-footer") { click_link "Privacy" }
    assert_current_path privacy_path
  end

  test "the store badges on the welcome page work without the gate" do
    visit root_path
    page.execute_script("document.querySelector('.lp-final').scrollIntoView()") # it fades in when seen
    within(".lp-final") { assert_selector "a.sb-badge", minimum: 2 }
    find(".lp-final a.sb-badge", match: :first).hover rescue nil
    assert_no_selector "dialog.guest-gate[open]"
  end

  test "members are never gated" do
    login_as create_member("gate_sys_member", welcomed_at: Time.current, seen_release_id: Announcement.maximum(:id).to_i,
                                               tour_completed_at: Time.current, onboarding_dismissed_at: Time.current), scope: :user
    visit post_path(@post)
    assert_no_selector "dialog.guest-gate", visible: :all
  end
end
