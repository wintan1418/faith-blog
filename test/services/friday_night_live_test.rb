# frozen_string_literal: true

require "test_helper"

# Friday Night Live: reminder at 18:00 UTC, live at 19:00, results at 20:00,
# each once; the top 3 earn seeds; results are tagged and pinned for a day.
class FridayNightLiveTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  FRIDAY = Date.new(2026, 12, 11)

  setup do
    ENV["AI_MODERATION_STUB"] = "1"
    @owner = create_member("brethreign_owner")
    @page = Page.create!(name: "Brethreign", handle: "brethreign", category: "community", created_by: @owner, staff_override: true)
    @page.memberships.find_or_initialize_by(user: @owner).update!(role: :owner, status: :active, accepted_at: Time.current)
    @ada = create_member("ada_finds")
    @ben = create_member("ben_finds")
    @cy = create_member("cy_finds")
    @off = create_member("no_fridays")
    @off.dismiss_card!(FridayNightLive::OPT_OUT_KEY)
  end
  teardown { ENV.delete("AI_MODERATION_STUB") }

  def at(hour) = Time.utc(FRIDAY.year, FRIDAY.month, FRIDAY.day, hour)

  test "a Friday gets a rotating activity; other days have no night" do
    assert_nil FridayNightLive.tonight(Time.utc(2026, 12, 10, 18))
    night = FridayNightLive.tonight(at(18))
    assert_includes FridayNight::ACTIVITIES.keys, night.activity
    assert_equal at(19), night.starts_at
    assert_equal [ FRIDAY, FRIDAY + 7, FRIDAY + 14, FRIDAY + 21 ], FridayNight.next_fridays(4, from: Date.new(2026, 12, 9))
  end

  test "reminder and live alerts go once each, never to members who turned them off" do
    travel_to(at(18)) do
      FridayNightLive.remind!
      FridayNightLive.remind!
    end
    night = FridayNight.find_by(night_on: FRIDAY)
    assert_equal 1, @ada.notifications.friday_night_live.count
    assert_equal 0, @off.notifications.friday_night_live.count
    assert_match(/starts in 1 hour/, @ada.notifications.friday_night_live.last.message)

    travel_to(at(19)) do
      FridayNightLive.go_live!
      FridayNightLive.go_live!
    end
    assert_equal 2, @ada.notifications.friday_night_live.count
    assert_match(/Friday Night Live is on/, @ada.notifications.friday_night_live.order(:created_at).last.message)
    assert_match(/starts in 1 hour/, @ada.notifications.friday_night_live.order(:created_at).first.message, "the reminder keeps its words")
    assert night.reload.live_sent_at
  end

  test "a skipped Friday sends nothing" do
    FridayNight.for(FRIDAY).update!(skipped: true)
    travel_to(at(18)) { FridayNightLive.remind! }
    travel_to(at(20)) { assert_nil FridayNightLive.results! }
    assert_equal 0, Notification.friday_night_live.count
  end

  test "Word Hunt race results: top 5 tagged, pinned, top 3 earn seeds, once" do
    FridayNight.for(FRIDAY).update!(activity: "word_hunt")
    hunt = WordHunt.create!(title: "Test", size: 3, grid: "ABC\nDEF\nGHI", words: [])
    { @ada => 3, @ben => 2, @cy => 1 }.each do |user, n|
      n.times { |i| WordHuntFind.create!(word_hunt: hunt, user: user, word: "#{user.username}#{i}", created_at: at(19) + 10.minutes) }
    end
    WordHuntFind.create!(word_hunt: hunt, user: @off, word: "early", created_at: at(18)) # before the hour: doesn't count

    post = nil
    travel_to(at(20)) do
      assert_enqueued_with(job: FridayNightUnpinJob) { post = FridayNightLive.results! }
    end
    text = post.content.to_plain_text
    assert_match(/@ada_finds · 3 words/, text)
    assert_match(/@cy_finds · 1 word\b/, text)
    assert_no_match(/no_fridays/, text)
    assert post.featured?
    assert_equal @page, post.page
    assert @ada.notifications.mentioned.exists?(notifiable: post), "winners are called out"
    assert_equal 50, SeedEvent.where(user: @ada, kind: "fnl_first").sum(:points)
    assert_equal 30, SeedEvent.where(user: @ben, kind: "fnl_second").sum(:points)
    assert_equal 20, SeedEvent.where(user: @cy, kind: "fnl_third").sum(:points)
    travel_to(at(20) + 5.minutes) { assert_nil FridayNightLive.results!, "only once" }

    FridayNightUnpinJob.perform_now(post.id)
    assert_not post.reload.featured?
  end

  test "nobody played: no post, but the night is closed" do
    travel_to(at(20)) { assert_nil FridayNightLive.results! }
    assert FridayNight.find_by(night_on: FRIDAY).results_at
  end
end
