# frozen_string_literal: true

require "application_system_test_case"

# Local time, used in a real browser at phone and desktop sizes: the chat
# header line, the inbox moon, the profile chip and the settings picker. The
# browser's live clock must agree with the server's.
module LocalTimeSystemChecks
  extend ActiveSupport::Concern

  included do
    include Warden::Test::Helpers

    setup do
      seen = { welcomed_at: Time.current, seen_release_id: Announcement.maximum(:id).to_i,
               tour_completed_at: Time.current, onboarding_dismissed_at: Time.current }
      @night_zone = zone_at_hour(1)
      @me = create_member("lts_me", time_zone: "America/Chicago", **seen)
      @ada = create_member("lts_ada", time_zone: @night_zone, **seen)
      @chat = Conversation.find_or_create_between!(@me, @ada)
      @chat.messages.create!(sender: @ada, body: "Loved your post on the new job. Catch up this week?")
      @chat.messages.create!(sender: @me, body: "Yes! Calling you Saturday")
      login_as @me, scope: :user
    end

    teardown { Warden.test_reset! }

    test "the chat header shows their time at night, kept live by the browser" do
      visit conversation_path(@chat)
      assert_selector ".msg-thread-head .ltime--chat.is-night .ltime-moon", visible: :visible
      expected = Time.current.in_time_zone(@night_zone).strftime("%-l:%M %P")
      assert_selector ".msg-thread-head .ltime--chat .ltime-time", text: /\A(#{Regexp.escape(expected)}|1:\d\d am)\z/

      # The header still fits: nothing pushed off the right edge.
      overflow = evaluate_script("(() => { const h = document.querySelector('.msg-thread-head'); return h.scrollWidth - h.clientWidth })()")
      assert_operator overflow, :<=, 1
      shot("chat")
    end

    test "the inbox shows a moon beside their name" do
      visit conversations_path
      assert_selector "#msg_rows .msg-row .ltime--inbox.is-night", visible: :visible
      shot("inbox")
    end

    test "the profile chip says how far ahead or behind" do
      visit user_path(@ada.username)
      assert_selector ".ltime--profile", text: /local time, .* (ahead of|behind) you|local time, same time as you/
      shot("profile")
    end

    test "settings: the time zone picker shows only when automatic is off" do
      visit edit_settings_privacy_path
      assert_selector "#local-time"
      assert_no_selector "#user_time_zone", visible: :visible
      find("#user_time_zone_auto").click
      assert_selector "#user_time_zone", visible: :visible
      select "(GMT+00:00) Edinburgh, London", from: "user_time_zone"
      choose "user_local_time_visibility_everyone", allow_label_click: true
      shot("settings")
      click_on "Save Changes"
      assert_text "Privacy settings updated."
      @me.reload
      assert_equal "Europe/London", @me.time_zone
      assert @me.local_time_for_everyone?
    end
  end

  # A zone where it's about `hour` o'clock right now.
  def zone_at_hour(hour)
    ActiveSupport::TimeZone.all.map { |z| z.tzinfo.identifier }.uniq
                           .find { |id| Time.current.in_time_zone(id).hour == hour } || "Asia/Tokyo"
  end

  def shot(name)
    return unless ENV["SHOTS"]

    execute_script("document.getElementById('fc-splash')?.remove()")
    save_screenshot(Rails.root.join("tmp/screenshots/local_time_#{name}_#{page.current_window.size.first}.png").to_s)
  end

  def browser_time_text(selector)
    find(selector, match: :first).text
  end
end

class LocalTimePhoneTest < ApplicationSystemTestCase
  driven_by :selenium, using: :headless_chrome, screen_size: [ 390, 844 ], options: { name: :local_time_phone } do |o|
    o.add_emulation(device_metrics: { width: 390, height: 844, pixelRatio: 2, touch: true })
  end

  include LocalTimeSystemChecks
end

class LocalTimeDesktopTest < ApplicationSystemTestCase
  driven_by :selenium, using: :headless_chrome, screen_size: [ 1280, 820 ], options: { name: :local_time_desktop }

  include LocalTimeSystemChecks
end
