# frozen_string_literal: true

require "test_helper"

# The Fix Log: each entry in config/fix_log.yml is posted once, oldest first,
# by the Brethreign Fix Log page, in plain words.
class FixLogTest < ActiveSupport::TestCase
  setup do
    @owner = create_member("fixlog_founder")
    @owner.update_columns(role: User.roles[:super_admin])
    official = Page.create!(name: "Brethreign", handle: "brethreign", category: "community", created_by: @owner, staff_override: true)
    official.memberships.create!(user: @owner, role: :owner, status: :active, accepted_at: Time.current)
  end

  test "every entry is complete and titles are unique" do
    entries = FixLog.entries
    assert entries.any?
    entries.each { |e| %w[title what fix].each { |k| assert e[k].present?, "#{e['title']} needs #{k}" } }
    assert_equal entries.size, entries.map { |e| e["title"] }.uniq.size
  end

  test "posts each entry once, in order, then nothing" do
    entries = FixLog.entries
    # One a day: a Page has one post a day (BotPages::DAILY_LIMITS).
    posted = entries.size.times.map { |day| travel_to(day.days.from_now) { FixLog.post! } }
    assert_equal entries.map { |e| "Fixed: #{e['title']}" }, posted.map(&:title)
    travel_to(entries.size.days.from_now) { assert_nil FixLog.post! }

    first = posted.first
    assert_equal "fixlog", first.page.handle
    assert first.page.verified_at
    text = first.content.to_plain_text
    [ "What happened", "What we did", "What you need to do", "Send feedback" ].each { |s| assert_includes text, s }
  end

  test "the scheduled job runs it" do
    assert_difference -> { FixLog.posts.count }, 1 do
      BotWriterJob.perform_now("fixes")
    end
  end
end
