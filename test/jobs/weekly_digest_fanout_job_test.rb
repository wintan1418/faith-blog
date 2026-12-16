# frozen_string_literal: true

require "test_helper"

# The weekly digest goes to a seventh of the members each day, so everyone
# still gets one a week but the sending stays inside the daily allowance.
class WeeklyDigestFanoutJobTest < ActiveJob::TestCase
  test "each day sends to the members whose id falls on that weekday, once a week each" do
    members = Array.new(9) { |i| create_member("digest_#{i}", email_notifications_enabled: true) }
    week = (Date.new(2026, 12, 13)..Date.new(2026, 12, 19)).to_a # Sunday to Saturday
    sent = week.sum do |day|
      before = enqueued_jobs.size
      WeeklyDigestFanoutJob.perform_now(day)
      batch = enqueued_jobs.size - before
      expected = User.where(active: true, email_notifications_enabled: true).where.not(email: [ nil, "" ])
                     .count { |u| u.id % 7 == day.wday }
      assert_equal expected, batch, "day #{day}"
      batch
    end
    assert_equal User.where(active: true, email_notifications_enabled: true).where.not(email: [ nil, "" ]).count, sent
    assert members.all?(&:persisted?)
  end
end
