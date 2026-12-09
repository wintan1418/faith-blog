# frozen_string_literal: true

require "test_helper"

# Christmas 2026: the countdown's content, the morning post from the
# Brethreign page (once a day), and the only two alerts (14 and 25 Dec).
class Christmas2026Test < ActiveSupport::TestCase
  setup do
    ENV["AI_MODERATION_STUB"] = "1"
    @owner = create_member("brethreign_owner")
    @page = Page.create!(name: "Brethreign", handle: "brethreign", category: "community", created_by: @owner, staff_override: true)
    @page.memberships.find_or_initialize_by(user: @owner).update!(role: :owner, status: :active, accepted_at: Time.current)
    @ada = create_member("ada_carols")
    @quiet = create_member("quiet_carols")
    @quiet.dismiss_card!(Christmas2026::OPT_OUT_KEY)
  end
  teardown { ENV.delete("AI_MODERATION_STUB") }

  test "seventeen days, 9 to 25 December, every one with an official song and no challenge" do
    days = Christmas2026.days
    assert_equal (Date.new(2026, 12, 9)..Date.new(2026, 12, 25)).to_a, days.map(&:date)
    assert_equal 5, days.count(&:carols?)
    assert_equal (1..12).to_a.reverse, days.select(&:twelve?).map(&:number)
    days.each do |d|
      assert_match(/\A[A-Za-z0-9_-]{11}\z/, d.song.youtube_id, d.slug)
      assert_includes d.song.url, d.song.youtube_id
      assert_predicate d.song.verified_author, :present?
      assert_predicate d.verse, :present?
      assert d.reflection.length <= 200, "#{d.slug}: keep the reflection short"
    end
    raw = YAML.load_file(Rails.root.join("config/christmas_2026.yml"), permitted_classes: [ Date ])
    assert raw.none? { |d| d.key?("challenge") }
    assert_equal "On the 12th day before Christmas, my True Love gave to me…", Christmas2026.day_for(Date.new(2026, 12, 14)).lead
    assert_equal "On Christmas Day, my True Love gave to me…", Christmas2026.day_for(Date.new(2026, 12, 25)).lead
    assert_equal [ Date.new(2026, 12, 14), Date.new(2026, 12, 25) ], days.select { |d| d.alert.present? }.map(&:date)
  end

  test "the morning post goes out once a day from the Brethreign page with the song" do
    travel_to(Time.utc(2026, 12, 9, 6)) do
      post = Christmas2026.post!
      assert_equal @page, post.page
      assert_equal "🎶 Carols on the way · Little Drummer Boy", post.title
      text = post.content.to_s
      assert_includes text, "https://www.youtube.com/watch?v=qJ_MGWio-vc"
      assert_includes text, "brethreign.com/christmas"
      assert_no_difference("Post.count") { assert_equal post, Christmas2026.post! }
    end
    assert_equal 0, Notification.where(notification_type: :christmas_countdown).count, "no alert on a carol day"
  end

  test "alerts only on the first of the 12 Days and on Christmas Day, once, honouring the opt-out" do
    travel_to(Time.utc(2026, 12, 14, 6)) do
      post = Christmas2026.post!
      assert_equal "🎄 The 12 Days of Christmas · Day 12: Hope", post.title
      alerted = Notification.where(notification_type: :christmas_countdown, notifiable: post)
      assert alerted.exists?(user: @ada)
      assert_not alerted.exists?(user: @quiet), "opted out"
      assert_no_difference("Notification.count") { Christmas2026.post! }
      n = alerted.find_by(user: @ada)
      assert_equal "🎄 The 12 Days of Christmas start today. Day 12: hope.", n.message_text(emoji: true)
      assert_equal "/christmas", n.target_path
    end
    travel_to(Time.utc(2026, 12, 15, 6)) do
      Christmas2026.post!
      assert_equal 0, Notification.where(notification_type: :christmas_countdown).where(created_at: 1.hour.ago..).count
    end
    travel_to(Time.utc(2026, 12, 25, 6)) do
      post = Christmas2026.post!
      assert Notification.where(notification_type: :christmas_countdown, notifiable: post).exists?(user: @ada)
    end
  end

  test "nothing outside the season" do
    travel_to(Time.utc(2026, 12, 8, 6)) { assert_nil Christmas2026.post! }
    travel_to(Time.utc(2026, 12, 26, 6)) { assert_nil Christmas2026.post! }
    assert_not Christmas2026.live?(Date.new(2026, 12, 8))
    assert Christmas2026.live?(Date.new(2026, 12, 26))
    assert_not Christmas2026.live?(Date.new(2026, 12, 27))
  end

  test "the status for today's card fits and carries the song" do
    day = Christmas2026.day_for(Date.new(2026, 12, 15))
    status = Christmas2026.build_status(@ada, day)
    assert status.valid?, status.errors.full_messages.inspect
    assert_includes status.body, "Peace"
    assert_equal day.song.url, status.song_url
    assert_equal "Silent Night (Live)", status.song_title
    assert_equal day.song.youtube_id, status.song_youtube_id
    assert_equal day.song.start, status.song_start
  end

  test "every Christmas song has a chorus start and a real YouTube id" do
    Christmas2026.days.each do |day|
      assert_match SongLink::YOUTUBE_ID, day.song.youtube_id, day.date.to_s
      assert_kind_of Integer, day.song.start, day.date.to_s
      assert_operator day.song.start, :<, 300, "#{day.date}: start is in the first five minutes"
    end
  end
end
