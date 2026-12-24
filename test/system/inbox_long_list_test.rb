# frozen_string_literal: true

require "application_system_test_case"

# A long inbox on a computer: the chat list is a fixed-height column, and each
# row (wrapped for the phone swipe) must keep its height instead of shrinking
# to nothing once there are more chats than fit (Dec 2026: the founder's
# 436 chats showed as an empty side pane).
class InboxLongListTest < ApplicationSystemTestCase
  include Warden::Test::Helpers

  driven_by :selenium, using: :headless_chrome, screen_size: [ 1440, 900 ], options: { name: :inbox_long_list_chrome }

  setup do
    seen = { welcomed_at: Time.current, seen_release_id: Announcement.maximum(:id).to_i,
             tour_completed_at: Time.current, onboarding_dismissed_at: Time.current }
    @me = create_member("long_inbox_me", **seen)
    25.times do |i|
      friend = create_member("long_inbox_#{i}", **seen)
      chat = Conversation.find_or_create_between!(@me, friend)
      Message.create!(conversation: chat, sender: friend, body: "Hello #{i}", created_at: i.minutes.ago)
    end
    login_as @me, scope: :user
  end

  teardown { Warden.test_reset! }

  test "every chat row keeps its height in a long list" do
    visit conversations_path
    assert_selector "#msg_rows .msg-swipe", count: 25
    heights = evaluate_script("[...document.querySelectorAll('#msg_rows .msg-swipe')].map(e => e.getBoundingClientRect().height)")
    assert heights.all? { |h| h > 40 }, "rows collapsed: #{heights.first(5).inspect}"
    assert_selector "#msg_rows .msg-row-name", text: "long_inbox_0"
  end
end
