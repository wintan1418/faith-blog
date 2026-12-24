# frozen_string_literal: true

require "test_helper"
require "minitest/mock"

# Quiet hours: pushes and emails that arrive during the member's quiet hours
# (their local time) wait and go out as one summary when the window ends.
# The in-app alert and the inbox are never held.
class QuietHoursTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper
  include ActionMailer::TestHelper

  NIGHT = Time.utc(2026, 12, 25, 2, 0)    # 3 am in Lagos
  MORNING = Time.utc(2026, 12, 25, 7, 30) # 8:30 am in Lagos

  setup do
    QuietHours.enforced = true
    @me = create_member("qh_me", time_zone: "Africa/Lagos")
    @marcus = create_member("qh_marcus")
    @ada = create_member("qh_ada")
    @me.push_subscriptions.create!(endpoint: "https://fcm.googleapis.com/fcm/send/qh", p256dh_key: "p", auth_key: "a")
    ENV["VAPID_PUBLIC_KEY"] = "test-public"
    ENV["VAPID_PRIVATE_KEY"] = "test-private"
  end

  teardown do
    ENV.delete("VAPID_PUBLIC_KEY")
    ENV.delete("VAPID_PRIVATE_KEY")
  end

  def message_from(sender, body)
    Conversation.find_or_create_between!(sender, @me).messages.create!(sender: sender, body: body)
  end

  def pushes
    sent = []
    WebPush.stub(:payload_send, ->(**kwargs) { sent << JSON.parse(kwargs[:message]) }) { yield }
    sent
  end

  test "the window, including one that crosses midnight" do
    zone = ActiveSupport::TimeZone["Africa/Lagos"]
    assert @me.in_quiet_hours?(zone.local(2026, 12, 24, 22, 0))
    assert @me.in_quiet_hours?(zone.local(2026, 12, 25, 6, 59))
    assert_not @me.in_quiet_hours?(zone.local(2026, 12, 25, 7, 0))
    assert_not @me.in_quiet_hours?(zone.local(2026, 12, 24, 21, 59))

    @me.update_columns(quiet_hours_start: 13, quiet_hours_end: 15)
    assert @me.in_quiet_hours?(zone.local(2026, 12, 24, 14, 0))
    assert_not @me.in_quiet_hours?(zone.local(2026, 12, 24, 22, 0))

    @me.update_columns(quiet_hours_enabled: false)
    assert_not @me.in_quiet_hours?(zone.local(2026, 12, 24, 14, 0))
  end

  test "it's their own time that counts" do
    @me.update_columns(time_zone: "America/Chicago")
    assert_not @me.reload.in_quiet_hours?(NIGHT) # 8 pm in Chicago
  end

  test "at night the push and email wait; the alert and the inbox don't" do
    travel_to NIGHT do
      sent = pushes do
        assert_no_enqueued_emails do
          perform_enqueued_jobs { message_from(@marcus, "Are you up?") }
        end
      end
      assert_empty sent
    end

    notification = @me.notifications.direct_message.sole
    assert notification.quiet_held.anybits?(Notification::QUIET_HELD_PUSH)
    assert notification.quiet_held.anybits?(Notification::QUIET_HELD_EMAIL)
    assert_equal 1, @me.unread_conversations_count
  end

  test "one summary in the morning, naming who wrote" do
    travel_to NIGHT do
      message_from(@marcus, "Morning prayer at 6?")
      message_from(@marcus, "Let me know")
      message_from(@ada, "Happy Christmas!")
    end

    travel_to MORNING do
      sent = nil
      assert_enqueued_emails 1 do
        sent = pushes { perform_enqueued_jobs(only: PushNotificationJob) { QuietHoursSummaryJob.perform_now } }
      end
      assert_equal 1, sent.size
      assert_equal "3 messages while you slept, from qh_marcus and qh_ada", sent.first["body"]
      assert_equal conversations_path, sent.first["url"]
      assert_equal QuietHoursSummary::PUSH_TAG, sent.first["tag"]
    end

    assert_equal 0, @me.notifications.held_for_quiet_hours.count

    # Nothing left to say the next time it runs.
    travel_to MORNING + 10.minutes do
      assert_empty pushes { QuietHoursSummaryJob.perform_now }
    end
  end

  test "no summary while still in quiet hours, and none for alerts already read" do
    travel_to NIGHT do
      message_from(@marcus, "Hello")
      assert_empty pushes { QuietHoursSummaryJob.perform_now }
    end
    assert_equal 1, @me.notifications.held_for_quiet_hours.count

    @me.notifications.update_all(read_at: Time.current)
    travel_to MORNING do
      assert_no_enqueued_emails do
        assert_empty pushes { QuietHoursSummaryJob.perform_now }
      end
    end
    assert_equal 0, @me.notifications.held_for_quiet_hours.count
  end

  test "summary wording" do
    summary = QuietHoursSummary.new(@me)
    chat = ->(actor) { Notification.new(user: @me, actor: actor, notification_type: :direct_message) }
    other = Notification.new(user: @me, actor: @ada, notifiable: @ada, notification_type: :new_follower, created_at: Time.current)

    assert_equal "1 message while you slept, from qh_marcus", summary.text_for([ chat.(@marcus) ])
    assert_match(/\A2 messages while you slept, from qh_marcus and qh_ada, and 1 other alert\z/, summary.text_for([ chat.(@marcus), chat.(@ada), other ]))
    assert_match(/\AWhile you slept: /, summary.text_for([ other ]))
  end

  test "settings change the window or turn it off" do
    sign_in @me
    get edit_settings_notifications_path
    assert_select "#quiet-hours input#quiet_hours_enabled[checked]"
    assert_select "#quiet_hours_start option[selected][value='22']"

    patch settings_notifications_path, params: { email_notifications_enabled: "1", quiet_hours: { enabled: "1", start: "23", end: "6" } }
    @me.reload
    assert_equal [ 23, 6 ], [ @me.quiet_hours_start, @me.quiet_hours_end ]
    assert @me.email_notifications_enabled?

    patch settings_notifications_path, params: { email_notifications_enabled: "1", quiet_hours: { enabled: "0", start: "99", end: "x" } }
    @me.reload
    assert_not @me.quiet_hours_enabled?
    assert_equal [ 23, 6 ], [ @me.quiet_hours_start, @me.quiet_hours_end ], "nonsense hours are ignored"
  end
end
