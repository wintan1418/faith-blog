# frozen_string_literal: true

require "test_helper"

# Catch-up (a day to four days away, only with something real) and "We missed
# you" (five to sixty days): one ladder of day 1, day 3, day 7, then quiet
# until they return; one a day at most; in their own waking hours.
class WinBackTest < ActiveSupport::TestCase
  include ActionMailer::TestHelper

  setup do
    ENV["AI_MODERATION_STUB"] = "1"
    @now = Time.utc(2026, 12, 10, 17)
    @away = create_member("drifted_dami", last_seen_at: @now - 6.days, confirmed_at: 1.month.ago)
    @friend = create_member("loyal_lee", last_seen_at: @now - 1.hour)
  end
  teardown { ENV.delete("AI_MODERATION_STUB") }

  test "who is eligible: away a day to 60 days, not staff, not opted out" do
    fresh = create_member("fresh_fay", last_seen_at: @now - 20.hours)
    gone = create_member("gone_gus", last_seen_at: @now - 90.days)
    staff = create_member("staff_sam", last_seen_at: @now - 10.days, role: :admin)
    quiet = create_member("quiet_qi", last_seen_at: @now - 10.days)
    quiet.dismiss_card!(WinBack::OPT_OUT_KEY)

    travel_to(@now) do
      assert WinBack.eligible?(@away, @now)
      [ fresh, gone, staff, quiet ].each { |u| assert_not WinBack.eligible?(u.reload, @now), u.username }
    end
  end

  test "the nudge lists what they actually missed" do
    Follow.create!(follower: @friend, following: @away, created_at: @now - 2.days)
    request = ConnectionRequest.new(sender: @friend, receiver: @away, created_at: @now - 1.day)
    request.save!(validate: false)

    travel_to(@now) do
      items = WinBack.items_for(@away, @now)
      texts = items.map { |i| i["text"] }
      assert_includes texts, "1 new follower"
      assert_includes texts, "1 person wants to connect with you"
      assert_operator items.size, :<=, 3
    end
  end

  test "with nothing personal it falls back to the week's best breath" do
    Post.create!(user: @friend, kind: :breath, status: :published, published_at: @now - 1.day, title: "Small wins", content: "Celebrate the small wins today")
    travel_to(@now) do
      items = WinBack.items_for(@away, @now)
      assert_equal 1, items.size
      assert_match(/Small wins/, items.first["text"])
    end
  end

  test "run sends an alert and queues an email, once a day at most" do
    travel_to(@now) do
      assert_enqueued_emails 1 do
        assert_equal 1, WinBack.run!(@now, hourly: false)
      end
      n = @away.notifications.we_missed_you.last
      assert n
      assert_match(/We missed you/, n.message)
      assert_equal 0, WinBack.run!(@now, hourly: false), "same day: nothing more"
    end
  end

  test "the ladder: day 1, day 3, day 7, then quiet until they return" do
    @away.update_columns(last_seen_at: @now - 25.hours)
    Comment.create!(post: Post.create!(user: @away, kind: :breath, status: :published, published_at: @now - 3.days, content: "Mine"), user: @friend, content: "Love this", created_at: @now - 2.hours)
    travel_to(@now) { assert WinBack.eligible?(@away.reload, @now), "a day away" }
    WinBackNudge.create!(user: @away, sent_on: @now.to_date, created_at: @now, tier: "catch_up")

    day2 = @now + 1.day
    travel_to(day2) { assert_not WinBack.eligible?(@away.reload, day2), "2nd waits for day 3" }
    day3 = @now + 2.days
    travel_to(day3) { assert WinBack.eligible?(@away.reload, day3), "day 3" }
    WinBackNudge.create!(user: @away, sent_on: day3.to_date, created_at: day3, tier: "catch_up")

    day5 = @now + 4.days
    travel_to(day5) { assert_not WinBack.eligible?(@away.reload, day5), "3rd waits for day 7" }
    day7 = @now + 6.days
    travel_to(day7) { assert WinBack.eligible?(@away.reload, day7), "day 7" }
    WinBackNudge.create!(user: @away, sent_on: day7.to_date, created_at: day7)

    day20 = @now + 19.days
    travel_to(day20) { assert_not WinBack.eligible?(@away.reload, day20), "three ignored: quiet" }
  end

  test "a day away with nothing real happening sends nothing" do
    @away.update_columns(last_seen_at: @now - 30.hours)
    Post.create!(user: @friend, kind: :breath, status: :published, published_at: @now - 1.day, title: "Small wins", content: "Celebrate")
    travel_to(@now) do
      assert_equal "catch_up", WinBack.tier_for(@away, @now)
      assert_nil WinBack.nudge!(@away, @now)
      assert_equal 0, WinBackNudge.where(user: @away).count
    end
  end

  test "a day away: the catch-up alert and email say what happened" do
    @away.update_columns(last_seen_at: @now - 30.hours)
    Follow.create!(follower: @away, following: @friend)
    Post.create!(user: @friend, kind: :breath, status: :published, published_at: @now - 3.hours, content: "Morning")
    Follow.create!(follower: @friend, following: @away, created_at: @now - 2.hours)
    travel_to(@now) do
      nudge = WinBack.nudge!(@away, @now)
      assert_equal "catch_up", nudge.tier
      texts = nudge.items.map { |i| i["text"] }
      assert_includes texts, "1 new follower"
      assert(texts.any? { |t| t.include?("who you follow, breathed") })
      assert_match(/\ASince you were last on: 1 new follower, and /, nudge.message)
      mail = WinBackMailer.with(nudge: nudge).we_missed_you
      assert_equal "1 new follower on Brethreign", mail.subject
      assert_match(/at most once a day/, mail.text_part.body.to_s)
      assert_match(%r{/settings/notifications/edit}, mail.header["List-Unsubscribe"].to_s)
    end
  end

  test "anonymous breaths never name the person behind them" do
    @away.update_columns(last_seen_at: @now - 30.hours)
    Follow.create!(follower: @away, following: @friend)
    Post.create!(user: @friend, kind: :breath, status: :published, published_at: @now - 3.hours, content: "Quietly", anonymous: true)
    travel_to(@now) { assert_nil WinBack.followed_breathed(@away, @now - 30.hours) }
  end

  test "sends in their own waking hours, at their usual hour" do
    lagos = create_member("lagos_lola", last_seen_at: Time.utc(2026, 12, 9, 13))  # 2pm Lagos
    travel_to(@now) do
      assert_equal 14, WinBack.send_hour(lagos, "Africa/Lagos")
      assert WinBack.due_now?(lagos, Time.utc(2026, 12, 10, 13))
      assert_not WinBack.due_now?(lagos, Time.utc(2026, 12, 10, 17))
    end
    owl = create_member("night_owl", last_seen_at: Time.utc(2026, 12, 9, 22, 30)) # 11:30pm Lagos
    assert_equal 21, WinBack.send_hour(owl, "Africa/Lagos"), "never at night: latest 9pm"
    early = create_member("early_ed", last_seen_at: Time.utc(2026, 12, 9, 4)) # 5am Lagos
    assert_equal 8, WinBack.send_hour(early, "Africa/Lagos"), "never before 8am"
  end

  test "stops after three nudges that didn't bring them back" do
    @away.update_columns(last_seen_at: @now - 30.days)
    3.times { |i| WinBackNudge.create!(user: @away, sent_on: (@now - (21 - (i * 7)).days).to_date, created_at: @now - (21 - (i * 7)).days) }
    WinBackNudge.where(user: @away).update_all("created_at = (sent_on::timestamp + interval '17 hours')")
    travel_to(@now + 1.day) { assert_not WinBack.eligible?(@away.reload, @now + 1.day) }
  end

  test "coming back resets the count" do
    3.times { |i| WinBackNudge.create!(user: @away, sent_on: (@now - (30 - i).days).to_date, created_at: @now - (30 - i).days) }
    travel_to(@now) { assert WinBack.eligible?(@away.reload, @now), "last seen after those nudges" }
  end

  test "nothing goes out before the first day" do
    early = Time.utc(2026, 12, 8, 17)
    @away.update_columns(last_seen_at: early - 6.days)
    travel_to(early) { assert_equal 0, WinBack.run!(early, hourly: false) }
  end

  test "email: personal list, settings link, no email when emails are off" do
    nudge = WinBackNudge.create!(user: @away, sent_on: @now.to_date, items: [ { "text" => "2 replies on your breaths while you were away", "path" => "/notifications" } ])
    mail = WinBackMailer.with(nudge: nudge).we_missed_you
    assert_equal [ @away.email ], mail.to
    assert_match(/2 replies on your breaths/, mail.html_part.body.to_s)
    assert_match(%r{/settings/notifications/edit}, mail.text_part.body.to_s)

    @away.update!(email_notifications_enabled: false)
    assert_nil WinBackMailer.with(nudge: nudge.reload).we_missed_you.message.to
  end

  test "the settings toggle turns it off and on" do
    user = create_member("toggle_tom")
    user.dismiss_card!(WinBack::OPT_OUT_KEY)
    assert user.reload.card_dismissed?(WinBack::OPT_OUT_KEY)
  end
end
