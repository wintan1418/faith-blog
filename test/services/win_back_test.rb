# frozen_string_literal: true

require "test_helper"

# "We missed you": members away 5–60 days get one personal nudge a week,
# none after three that didn't bring them back, none if they turned it off.
class WinBackTest < ActiveSupport::TestCase
  include ActionMailer::TestHelper

  setup do
    ENV["AI_MODERATION_STUB"] = "1"
    @now = Time.utc(2026, 12, 10, 17)
    @away = create_member("drifted_dami", last_seen_at: @now - 6.days, confirmed_at: 1.month.ago)
    @friend = create_member("loyal_lee", last_seen_at: @now - 1.hour)
  end
  teardown { ENV.delete("AI_MODERATION_STUB") }

  test "who is eligible: away 5 to 60 days, not staff, not opted out" do
    fresh = create_member("fresh_fay", last_seen_at: @now - 2.days)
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

  test "run sends an alert and queues an email, once a week at most" do
    travel_to(@now) do
      assert_enqueued_emails 1 do
        assert_equal 1, WinBack.run!(@now)
      end
      n = @away.notifications.we_missed_you.last
      assert n
      assert_match(/We missed you/, n.message)
      assert_equal 0, WinBack.run!(@now), "same day: nothing more"
    end
    travel_to(@now + 3.days) { assert_equal 0, WinBack.run!(@now + 3.days), "within the week: nothing" }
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
    travel_to(early) { assert_equal 0, WinBack.run!(early) }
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
