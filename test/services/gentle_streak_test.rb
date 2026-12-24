# frozen_string_literal: true

require "test_helper"

# The gentle streak: days in a row someone showed up (a breath, a reply, a
# prayer), with one rest day a week that never breaks it.
class GentleStreakTest < ActiveSupport::TestCase
  setup do
    ENV["AI_MODERATION_STUB"] = "1"
    @me = create_member("gs_me")
    @other = create_member("gs_other")
    @today = Date.new(2026, 12, 24) # a Thursday
    @prayer_post = Post.create!(user: @other, title: "Please pray", content: "For my mum's surgery", status: :published,
                                moderation_status: :approved, published_at: 30.days.ago)
  end
  teardown { ENV.delete("AI_MODERATION_STUB") }

  def at(date) = Time.find_zone("Africa/Lagos").local(date.year, date.month, date.day, 12)

  def breathed(date)
    Post.create!(user: @me, title: "", content: "Grateful today #{date}", status: :published,
                 moderation_status: :approved, published_at: at(date)).tap { |p| p.update_columns(created_at: at(date)) }
  end

  def replied(date)
    Comment.create!(post: @prayer_post, user: @me, content: "Praying with you").tap { |c| c.update_columns(created_at: at(date)) }
  end

  def prayed(date)
    PrayerIntercession.create!(post: @prayer_post, user: @me).tap { |p| p.update_columns(created_at: at(date)) }
  end

  def streak = GentleStreak.for(@me, today: @today)

  test "nothing yet is no streak" do
    assert_equal 0, streak.days
    assert_not streak.any?
  end

  test "breathing, replying and praying all count, one day each" do
    breathed(@today)
    replied(@today - 1)
    prayed(@today - 2)
    replied(@today - 2)
    assert_equal 3, streak.days
    assert streak.today_done
  end

  test "today not done yet doesn't break it" do
    (1..4).each { |n| breathed(@today - n) }
    assert_equal 4, streak.days
    assert_not streak.today_done
    assert_equal :today, streak.week[3]
  end

  test "one rest day a week keeps the run going" do
    [ 0, 1, 3, 4, 5 ].each { |n| breathed(@today - n) } # Tuesday the 22nd off
    assert_equal 5, streak.days
    assert_equal %i[done rest done done later later later], streak.week
  end

  test "a second day off in the same week ends the run" do
    [ 0, 2 ].each { |n| breathed(@today - n) } # Wednesday and Monday off, both this week
    breathed(@today - 4) # last Sunday: past the second day off, so not counted
    assert_equal 2, streak.days
  end

  test "each week gets its own rest day" do
    # Every day for three weeks, minus one day in each.
    days = (0..17).map { |n| @today - n }
    off = [ @today - 1, @today - 8, @today - 15 ]
    (days - off).each { |d| breathed(d) }
    assert_equal 15, streak.days
  end

  test "milestones show on the day they're reached" do
    (0..6).each { |n| breathed(@today - n) }
    assert_equal 7, streak.milestone
    assert_equal 21, streak.next_milestone
  end

  test "days count in the member's own time zone" do
    late = Time.find_zone("Africa/Lagos").local(2026, 12, 20, 23, 30) # 22:30 UTC, still the 20th in Lagos
    Post.create!(user: @me, title: "", content: "Late breath", status: :published, moderation_status: :approved,
                 published_at: late).update_columns(created_at: late)
    assert_equal 1, GentleStreak.for(@me, today: Date.new(2026, 12, 20)).days
    assert_equal 0, GentleStreak.for(@me, today: Date.new(2026, 12, 23)).days, "the 21st and 22nd both missed"
  end
end
