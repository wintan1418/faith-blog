require "test_helper"

class AdminLiveEventsTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    ENV["AI_MODERATION_STUB"] = "1"
    @admin = create_member("live_admin", role: :admin)
    @member = create_member("live_plain")
  end

  test "members can't reach it" do
    sign_in @member
    get admin_live_events_path
    assert_redirected_to root_path
  end

  test "create in Lagos time with a YouTube link, then run it" do
    sign_in @admin
    get new_admin_live_event_path
    assert_response :success
    post admin_live_events_path, params: { live_event: { title: "Crossover Night 2026", tagline: "Pray the year in",
                                                          starts_at_lagos: "2026-12-31T22:00", ends_at_lagos: "2027-01-01T02:00",
                                                          stream_link: "https://www.youtube.com/live/7P7solcZZzI?si=x" } }
    event = LiveEvent.last
    assert_redirected_to edit_admin_live_event_path(event)
    assert_equal "crossover-night-2026", event.slug
    assert_equal Time.utc(2026, 12, 31, 21), event.starts_at
    assert_equal "7P7solcZZzI", event.youtube_video_id

    event.update!(starts_at: 5.minutes.ago, ends_at: 2.hours.from_now)
    get edit_admin_live_event_path(event)
    assert_response :success
    assert_select ".adm-live-stat", 9

    ends = event.ends_at
    post extend_hour_admin_live_event_path(event)
    assert_in_delta (ends + 1.hour).to_f, event.reload.ends_at.to_f, 1

    update = event.live_updates.create!(user: @member, body: "something bad")
    delete remove_update_admin_live_event_path(event, update_id: update.id)
    assert update.reload.removed?

    post end_now_admin_live_event_path(event)
    assert event.reload.ended?
  end

  test "channel links and bad links" do
    event = LiveEvent.new(title: "X", starts_at: 1.hour.from_now, ends_at: 3.hours.from_now)
    event.stream_link = "https://www.youtube.com/channel/UCGRJJLexzrDWInPOycF89DQ"
    assert_equal "UCGRJJLexzrDWInPOycF89DQ", event.youtube_channel_id
    event.stream_link = "https://youtu.be/7P7solcZZzI"
    assert_equal "7P7solcZZzI", event.youtube_video_id
    event.stream_link = "https://example.com/not-youtube"
    assert_not event.valid?
    event.ends_at = event.starts_at - 1.hour
    event.valid?
    assert_includes event.errors.full_messages.join, "must be after the start"
  end

  test "announce queues the alert" do
    sign_in @admin
    event = LiveEvent.create!(title: "Now", starts_at: 1.minute.ago, ends_at: 1.hour.from_now)
    assert_enqueued_with(job: LiveEventAnnounceJob) { post announce_admin_live_event_path(event) }
  end
end
