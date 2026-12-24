# frozen_string_literal: true

require "test_helper"

# Send later: scheduling rules, the morning time, and delivery that goes
# through the normal Message (so blocks still apply) exactly once.
class ScheduledMessageTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  setup do
    @ada = create_member("sm_ada", time_zone: "Africa/Lagos")
    @ben = create_member("sm_ben", time_zone: "America/Chicago")
    @chat = Conversation.find_or_create_between!(@ada, @ben)
  end

  def schedule(at: 2.hours.from_now, body: "Good morning Ben", sender: @ada)
    @chat.scheduled_messages.create!(sender: sender, body: body, send_at: at)
  end

  test "next morning is 8 am in their zone, today if it's still early" do
    zone = ActiveSupport::TimeZone["America/Chicago"]
    late = zone.local(2026, 12, 24, 23, 30)
    early = zone.local(2026, 12, 25, 5, 0)

    assert_equal zone.local(2026, 12, 25, 8, 0), ScheduledMessage.next_morning(zone, late)
    assert_equal zone.local(2026, 12, 25, 8, 0), ScheduledMessage.next_morning(zone, early)
    assert_equal zone.local(2026, 12, 26, 8, 0), ScheduledMessage.next_morning(zone, zone.local(2026, 12, 25, 9, 0))
  end

  test "queues a job for its send time" do
    assert_enqueued_with(job: SendScheduledMessageJob) { schedule }
  end

  test "must be in the future, within 30 days, in your own chat" do
    assert_not @chat.scheduled_messages.build(sender: @ada, body: "x", send_at: 1.minute.ago).valid?
    assert_not @chat.scheduled_messages.build(sender: @ada, body: "x", send_at: 31.days.from_now).valid?
    assert_not @chat.scheduled_messages.build(sender: @ada, body: "", send_at: 1.hour.from_now).valid?

    stranger = create_member("sm_stranger")
    assert_not @chat.scheduled_messages.build(sender: stranger, body: "x", send_at: 1.hour.from_now).valid?
  end

  test "is not sent before its time" do
    scheduled = schedule
    assert_no_difference -> { Message.count } do
      SendScheduledMessageJob.perform_now(scheduled.id)
    end
    assert scheduled.reload.pending?
  end

  test "sends once at its time, as a normal message" do
    scheduled = schedule
    travel 3.hours do
      assert_difference -> { @chat.messages.count }, 1 do
        SendScheduledMessageJob.perform_now(scheduled.id)
        ScheduledMessagesSweepJob.perform_now
        SendScheduledMessageJob.perform_now(scheduled.id)
      end
    end
    scheduled.reload
    assert scheduled.sent?
    assert_equal "Good morning Ben", scheduled.message.body
    assert_equal @ada, scheduled.message.sender
  end

  test "the sweep sends ones whose job was lost" do
    scheduled = schedule
    travel 3.hours do
      ScheduledMessagesSweepJob.perform_now
    end
    assert scheduled.reload.sent?
  end

  test "send now goes straight away" do
    scheduled = schedule(at: 2.days.from_now)
    assert scheduled.deliver!(now: true).persisted?
    assert scheduled.reload.sent?
  end

  test "a cancelled or edited-later message is not sent by the old job" do
    cancelled = schedule
    cancelled.cancel!
    moved = schedule(body: "Moved")
    moved.update!(send_at: 2.days.from_now)

    travel 3.hours do
      assert_no_difference -> { Message.count } do
        SendScheduledMessageJob.perform_now(cancelled.id)
        SendScheduledMessageJob.perform_now(moved.id)
      end
    end
    assert cancelled.reload.cancelled?
    assert moved.reload.pending?
  end

  test "a block made after scheduling stops it" do
    scheduled = schedule
    MessageBlock.create!(blocker: @ben, blocked: @ada)

    travel 3.hours do
      assert_no_difference -> { Message.count } do
        SendScheduledMessageJob.perform_now(scheduled.id)
      end
    end
    scheduled.reload
    assert scheduled.failed?
    assert_match(/blocked/i, scheduled.failure_reason)
  end
end
