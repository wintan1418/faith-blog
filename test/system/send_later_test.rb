# frozen_string_literal: true

require "application_system_test_case"

# Send later in a real browser at phone and desktop sizes: the night note
# appears once you type, schedules for their morning, the waiting bubble and
# the inbox list work, and the + menu picker schedules any time.
module SendLaterSystemChecks
  extend ActiveSupport::Concern

  included do
    include Warden::Test::Helpers

    setup do
      seen = { welcomed_at: Time.current, seen_release_id: Announcement.maximum(:id).to_i,
               tour_completed_at: Time.current, onboarding_dismissed_at: Time.current }
      night = ActiveSupport::TimeZone.all.map { |z| z.tzinfo.identifier }.uniq
                                     .find { |id| Time.current.in_time_zone(id).hour == 1 } || "Asia/Tokyo"
      @me = create_member("slt_me", time_zone: "America/Chicago", **seen)
      @ada = create_member("slt_ada", time_zone: night, **seen)
      @chat = Conversation.find_or_create_between!(@me, @ada)
      @chat.messages.create!(sender: @ada, body: "Talk tomorrow?")
      login_as @me, scope: :user
    end

    teardown { Warden.test_reset! }

    test "the night note schedules for their morning, then edit and cancel from the inbox" do
      visit conversation_path(@chat)
      assert_no_selector ".sl-nudge", visible: :visible
      find("#message_body").fill_in(with: "Morning! Thinking of you")
      assert_selector ".sl-nudge", visible: :visible, text: /for slt_ada\. They may be asleep\./
      assert_selector ".sl-nudge-mine", text: /That is .* for you\./
      shot("nudge")

      click_on "Send at 8:00 am slt_ada's time"
      assert_selector ".sl-bubble", text: "Morning! Thinking of you"
      assert_equal "", find("#message_body").value
      assert_equal 1, ScheduledMessage.pending.count
      shot("bubble")

      visit conversations_path
      within("#scheduled_inbox") do
        assert_text "Scheduled"
        assert_text "slt_ada's time"
        find("summary", text: "Edit").click
        find(".sl-edit-body").fill_in(with: "Edited for later")
        shot("inbox_edit")
        click_on "Save"
      end
      assert_selector "#scheduled_inbox .sl-inbox-snippet", text: "Edited for later"
      assert_equal "Edited for later", ScheduledMessage.last.body

      within("#scheduled_inbox") { click_on "Cancel" }
      assert_no_selector "#scheduled_inbox .sl-inbox-row"
      assert ScheduledMessage.last.cancelled?
    end

    test "send later from the + menu at a picked time, then send now" do
      visit conversation_path(@chat)
      find("#message_body").fill_in(with: "Picked time")
      execute_script("document.getElementById('fc-splash')?.remove()")
      find(".msg-attach-btn").click
      find(".msg-attach-item", text: "Send later").click
      assert_selector ".sl-picker", visible: :visible
      shot("picker")
      within(".sl-picker") { click_on "Schedule" }
      assert_selector ".sl-bubble", text: "Picked time"
      assert ScheduledMessage.last.send_at > Time.current

      within(".sl-bubble") { click_on "Send now" }
      assert_no_selector ".sl-bubble"
      assert_selector "#messages", text: "Picked time"
      assert ScheduledMessage.last.sent?
    end
  end

  def shot(name)
    return unless ENV["SHOTS"]

    execute_script("document.getElementById('fc-splash')?.remove()")
    save_screenshot(Rails.root.join("tmp/screenshots/send_later_#{name}_#{page.current_window.size.first}.png").to_s)
  end
end

class SendLaterPhoneTest < ApplicationSystemTestCase
  driven_by :selenium, using: :headless_chrome, screen_size: [ 390, 844 ], options: { name: :send_later_phone } do |o|
    o.add_emulation(device_metrics: { width: 390, height: 844, pixelRatio: 2, touch: true })
  end

  include SendLaterSystemChecks
end

class SendLaterDesktopTest < ApplicationSystemTestCase
  driven_by :selenium, using: :headless_chrome, screen_size: [ 1280, 820 ], options: { name: :send_later_desktop }

  include SendLaterSystemChecks
end
