require "test_helper"

class LiveEventsTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    ENV["AI_MODERATION_STUB"] = "1"
    @event = LiveEvent.create!(title: "The Experience", slug: "the-experience", tagline: "Worship night",
                               starts_at: 10.minutes.ago, ends_at: 5.hours.from_now)
    @member = create_member("live_member")
  end

  test "anyone can read along, with a way to join" do
    get live_event_path(@event)
    assert_response :success
    assert_select ".lv-title", "The Experience"
    assert_select "a.lv-checkin-btn[href*='return_to=%2Flive%2Fthe-experience'][href*='utm_source=live']", 2
    assert_select "a.lv-guest-composer[href^='/users/sign_up']"
    assert_select "form.lv-form", 0
    get live_event_wall_path(@event)
    assert_response :success
    assert_select "turbo-frame#live_wall"
  end

  test "guests can't post or check in" do
    post live_event_updates_path(@event), params: { live_update: { body: "Hello" } }
    assert_redirected_to new_user_session_path
    assert_equal 0, LiveUpdate.count
  end

  test "a member posts an update and checks in" do
    sign_in @member
    get live_event_path(@event)
    assert_select "form.lv-form"
    post live_event_updates_path(@event), params: { live_update: { body: "  The hall is full!  ", kind: "update" } }, as: :turbo_stream
    assert_response :success
    assert_equal "The hall is full!", LiveUpdate.last.body
    get live_event_path(@event)
    assert_select ".lv-update-text", "The hall is full!"

    post live_event_checkin_path(@event, kind: "there"), as: :turbo_stream
    post live_event_checkin_path(@event, kind: "home"), as: :turbo_stream
    assert_equal [ "home" ], @event.live_checkins.pluck(:kind)
    assert_equal 1, @event.home_count
  end

  test "too long or empty updates are refused; ended events take no updates" do
    sign_in @member
    post live_event_updates_path(@event), params: { live_update: { body: "x" * 281 } }
    post live_event_updates_path(@event), params: { live_update: { body: "   " } }
    assert_equal 0, LiveUpdate.count
    @event.update!(ends_at: 1.minute.ago)
    post live_event_updates_path(@event), params: { live_update: { body: "late" } }
    assert_equal 0, LiveUpdate.count
  end

  test "the feed shows the banner while it's on" do
    sign_in @member
    get feed_path
    assert_select "a.lv-banner.is-live[href='#{live_event_path(@event)}']"
    @event.update!(starts_at: 3.hours.from_now, ends_at: 9.hours.from_now)
    get feed_path
    assert_select "a.lv-banner:not(.is-live) [data-live-starts-at-value]"
    get live_event_path(@event)
    assert_select ".lv-countdown [data-live-target=h]"
    @event.update!(starts_at: 13.hours.from_now, ends_at: 20.hours.from_now)
    get feed_path
    assert_select "a.lv-banner", 0
  end

  test "moderation takes down what's on the remove list" do
    update = @event.live_updates.create!(user: @member, body: "bad words")
    bad = Ai::Moderation::Result.new(safe: false, severity: "high", categories: [ "sexual" ], score: 0.99,
                                      summary: "x", recommended_action: "remove")
    Ai::Moderation::Reviewer.stub(:call, bad) do
      Ai::Moderation::Leniency.stub(:remove?, true) { LiveUpdateModerationJob.perform_now(update) }
    end
    assert update.reload.removed?
    get live_event_path(@event)
    assert_select ".lv-update", 0
  end

  test "the organisers' YouTube stream plays in the page, with a fallback link" do
    @event.update!(youtube_video_id: "7P7solcZZzI")
    get live_event_path(@event)
    assert_select "iframe[src^='https://www.youtube.com/embed/7P7solcZZzI']"
    assert_select "a.lv-stream-link[href='https://www.youtube.com/watch?v=7P7solcZZzI']"
    @event.update!(youtube_video_id: nil, youtube_channel_id: "UCGRJJLexzrDWInPOycF89DQ")
    get live_event_path(@event)
    assert_select "iframe[src*='live_stream?channel=UCGRJJLexzrDWInPOycF89DQ']"
    assert_not @event.update(youtube_video_id: "bad id\"><script>")
  end

  test "anyone can cheer; the count goes up and odd emoji fall back to the first" do
    post live_event_cheer_path(@event), params: { emoji: "🔥" }
    assert_response :no_content
    sign_in @member
    post live_event_cheer_path(@event), params: { emoji: "<script>" }
    assert_equal 2, @event.reload.cheers_count
    get live_event_path(@event)
    assert_select ".lv-cheer", 4
    assert_select "##{ActionView::RecordIdentifier.dom_id(@event, :cheers)}", "2"
  end

  test "the invite card carries who invited" do
    sign_in @member
    get live_event_path(@event)
    assert_select "a.lv-inv.is-wa[href^='https://wa.me/?text='][href*='utm_content%3Dlive_member']"
    assert_select "a.lv-inv.is-x[href^='https://x.com/intent/post']"
  end

  test "watching now counts open pages seen in the last minute or so" do
    post live_event_ping_path(@event), params: { viewer: "a" * 24 }, as: :json
    assert_equal 1, response.parsed_body["watching"]
    post live_event_ping_path(@event), params: { viewer: "b" * 24 }
    post live_event_ping_path(@event), params: { viewer: "a" * 24 }
    assert_equal 2, response.parsed_body["watching"]
    post live_event_ping_path(@event), params: { viewer: "<bad>" }
    assert_equal 2, response.parsed_body["watching"]
    LiveViewer.where(token: "b" * 24).update_all(seen_at: 2.minutes.ago)
    get live_event_path(@event)
    assert_select "[data-live-watching]", "1"
  end
end

class LiveEventAnnounceTest < ActiveSupport::TestCase
  test "every member gets one alert linking to the live page" do
    event = LiveEvent.create!(title: "The Experience 21", slug: "te21", starts_at: 5.minutes.ago, ends_at: 6.hours.from_now)
    a = create_member("ann_a")
    b = create_member("ann_b")
    LiveEventAnnounceJob.perform_now(event)
    LiveEventAnnounceJob.perform_now(event)
    [ a, b ].each do |u|
      n = u.notifications.live_event.sole
      assert_equal "/live/te21", n.target_path
      assert_includes n.web_message, "The Experience 21 is live on Brethreign"
    end
  end
end
