# frozen_string_literal: true

require "test_helper"

# Reminders and occasions follow the member's own time zone, not Lagos.
class LocalZoneRemindersTest < ActiveSupport::TestCase
  setup do
    @ada = create_member("lzr_ada", time_zone: "America/Chicago")
  end

  test "a new Bible habit starts in the member's zone" do
    assert_equal "America/Chicago", BibleHabit.for(@ada).time_zone

    nobody_known = create_member("lzr_unknown")
    assert_equal BibleHabit::DEFAULT_ZONE, BibleHabit.for(nobody_known).time_zone
  end

  test "the Bible reminder moves when the device reports a new zone" do
    habit = BibleHabit.for(@ada)
    habit.update!(reminder_enabled: true, reminder_minute: 7 * 60)

    @ada.report_time_zone!("Europe/London")
    habit.reload
    assert_equal "Europe/London", habit.time_zone
    assert_equal 7, habit.next_reminder_after(Time.utc(2026, 12, 24, 12)).in_time_zone("Europe/London").hour
  end

  test "timed alerts use the device zone first" do
    assert_equal "America/Chicago", MemberTimeZone.for(@ada)
  end

  test "an occasion starts at midnight on the member's own clock" do
    christmas = Celebration.new(name: "Christmas", time_zone: "Africa/Lagos",
                                starts_at: ActiveSupport::TimeZone["Africa/Lagos"].local(2026, 12, 25),
                                ends_at: ActiveSupport::TimeZone["Africa/Lagos"].local(2026, 12, 26))
    chicago = ActiveSupport::TimeZone["America/Chicago"]

    evening_before = chicago.local(2026, 12, 24, 20) # already Christmas in Lagos
    assert christmas.running?(evening_before)
    assert_not christmas.running_for?(chicago, evening_before)
    assert christmas.running_for?(chicago, chicago.local(2026, 12, 25, 20)) # still Christmas in Chicago, over in Lagos
    assert_not christmas.running?(chicago.local(2026, 12, 25, 20))
    assert christmas.running_for?(nil, evening_before), "without a zone, the occasion's own zone decides"
  end

  test "an occasion set for an exact moment stays at that moment" do
    live = Celebration.new(name: "Live", time_zone: "Africa/Lagos", starts_at: 1.hour.ago.change(min: 7), ends_at: 3.hours.from_now)
    assert live.running_for?(ActiveSupport::TimeZone["America/Chicago"])
  end
end
