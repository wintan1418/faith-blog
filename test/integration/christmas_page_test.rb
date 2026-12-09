# frozen_string_literal: true

require "test_helper"

# /christmas: open to guests, today highlighted, later days wrapped, the song
# of the day as the star; members can put today's card on their Status; the
# feed's "Happening now" shows the countdown until Boxing Day.
class ChristmasPageTest < ActionDispatch::IntegrationTest
  setup do
    ENV["AI_MODERATION_STUB"] = "1"
    @member = create_member("xmas_member", created_at: 30.days.ago)
  end
  teardown { ENV.delete("AI_MODERATION_STUB") }

  test "a guest sees today's carol, with later days wrapped" do
    travel_to(Time.utc(2026, 12, 9, 9)) do
      get christmas_path
      assert_response :success
      assert_select "[data-testid=christmas-today]", text: /Bring what you have/
      assert_select "[data-testid=christmas-song]", text: /Little Drummer Boy/
      assert_select "[data-testid=christmas-play]"
      assert_select "a.xm-yt[href=?]", "https://www.youtube.com/watch?v=qJ_MGWio-vc"
      assert_select "[data-controller=christmas][data-christmas-embed-value*='youtube-nocookie.com/embed/qJ_MGWio-vc']"
      assert_select "[data-testid=christmas-locked-2026-12-10]"
      assert_select "a[data-testid=christmas-day-2026-12-10]", false
      assert_select "[data-testid=christmas-share-status]", false
      assert_select "a.xm-btn.is-status[href=?]", new_user_registration_path
      assert_select "[data-testid=christmas-share-picture]"
      assert_select "[data-testid=christmas-copy-link]"
      assert_no_match(/challenge/i, response.body)
    end
  end

  test "a member sees the day, can revisit past days but not open future ones" do
    sign_in @member
    travel_to(Time.utc(2026, 12, 15, 9)) do
      get christmas_path
      assert_select "[data-testid=christmas-today]", text: /On the 11th day before Christmas, my True Love gave to me/
      assert_select ".xm-gift", text: /Peace/
      assert_select "a.xm-day.is-current[href=?]", christmas_path(day: "2026-12-15")
      assert @member.reload.dismissed_cards.include?(Christmas2026.seen_key(Date.new(2026, 12, 15)))

      get christmas_path(day: "2026-12-10")
      assert_select "[data-testid=christmas-song]", text: /O Come, O Come, Emmanuel/
      assert_select "[data-testid=christmas-share-status]", false, "only today's card goes on a Status"

      get christmas_path(day: "2026-12-20")
      assert_select ".xm-gift", text: /Peace/, message: "a future day falls back to today"

      get christmas_path(day: "not-a-date")
      assert_response :success
    end
  end

  test "share to my Status puts today's card up with the song" do
    sign_in @member
    travel_to(Time.utc(2026, 12, 14, 9)) do
      get christmas_path
      assert_select "[data-testid=christmas-share-status]"
      assert_difference("Status.count", 1) { post christmas_status_path }
      status = Status.order(:id).last
      assert_equal @member, status.user
      assert_includes status.body, "Hope"
      assert_equal "Noel (Live)", status.song_title
      assert_redirected_to status_viewer_path(@member.username, status: status.id)
    end
  end

  test "with the card picture, share to my Status makes a photo status with the song at its chorus" do
    sign_in @member
    travel_to(Time.utc(2026, 12, 14, 9)) do
      day = Christmas2026.current
      png = Rack::Test::UploadedFile.new(Rails.root.join("test/fixtures/files/status-photo.jpg"), "image/png")
      assert_difference("Status.count", 1) { post christmas_status_path, params: { image: png } }
      status = Status.order(:id).last
      assert status.kind_photo?
      assert status.image.attached?
      assert_equal "image/webp", status.image.blob.content_type
      assert_equal [ day.song.youtube_id, day.song.start ], [ status.song_youtube_id, status.song_start ]
      assert_operator status.song_start, :>, 0, "starts at the chorus, not the intro"
      assert_nil status.body, "no caption: the card already says it"
      assert_redirected_to status_viewer_path(@member.username, status: status.id)
    end
  end

  test "a broken picture falls back to the text card, still with the song" do
    sign_in @member
    travel_to(Time.utc(2026, 12, 14, 9)) do
      Dir.mktmpdir do |dir|
        path = File.join(dir, "x.png")
        File.write(path, "not a picture")
        post christmas_status_path, params: { image: Rack::Test::UploadedFile.new(path, "image/png") }
      end
      status = Status.order(:id).last
      assert status.kind_text?
      assert_equal Christmas2026.current.song.youtube_id, status.song_youtube_id
    end
  end

  test "share to my Status needs an account and the season" do
    post christmas_status_path
    assert_redirected_to new_user_session_path
    sign_in @member
    travel_to(Time.utc(2026, 12, 1, 9)) do
      assert_no_difference("Status.count") { post christmas_status_path }
      assert_redirected_to christmas_path
    end
  end

  test "the feed's Happening now carries the countdown until Boxing Day" do
    sign_in @member
    travel_to(Time.utc(2026, 12, 9, 9)) do
      get feed_path
      assert_select "a[data-testid=happening-christmas].is-todo[href=?]", christmas_path
      assert_select "[data-testid=happening-christmas] .hn-num", text: "16"
      assert_select "[data-testid=happening-christmas]", text: /days to go/
      get christmas_path
      get feed_path
      assert_select "a[data-testid=happening-christmas]:not(.is-todo)"
    end
    travel_to(Time.utc(2026, 12, 14, 9)) do
      get feed_path
      assert_select "[data-testid=happening-christmas]", text: /12 Days.*Day 12/m
      assert_select "a[data-testid=happening-christmas].is-todo", 1, "a new day brings the dot back"
    end
    travel_to(Time.utc(2026, 12, 13, 9)) do
      get feed_path
      assert_select "[data-testid=happening-christmas] .hn-num", text: "12"
      assert_select "[data-testid=happening-christmas]", text: /days to go/
    end
    travel_to(Time.utc(2026, 12, 13, 23, 30)) do # 00:30 on the 14th in Lagos: the 12 Days have begun
      get feed_path
      assert_select "[data-testid=happening-christmas]", text: /12 Days.*Day 12/m
    end
    travel_to(Time.utc(2026, 12, 25, 9)) do
      get feed_path
      assert_select "[data-testid=happening-christmas] .hn-num", text: "★"
      assert_select "[data-testid=happening-christmas]", text: /Day 1 · Christmas/
      assert_no_match(/days to go/, css_select("[data-testid=happening-christmas]").text)
    end
    travel_to(Time.utc(2026, 12, 8, 9)) { get feed_path; assert_select "[data-testid=happening-christmas]", false }
    travel_to(Time.utc(2026, 12, 27, 9)) { get feed_path; assert_select "[data-testid=happening-christmas]", false }
  end

  test "the badge counts the 12 Days in phase 2, and days to Christmas only for carols" do
    {
      Time.utc(2026, 12, 9, 9)  => [ "16 days to Christmas", "Carols on the way · 9 Dec" ],
      Time.utc(2026, 12, 14, 9) => [ "12 Days of Christmas · Day 12", "Day 12 of 12" ],
      Time.utc(2026, 12, 24, 9) => [ "12 Days of Christmas · Day 2", "Day 2 of 12" ],
      Time.utc(2026, 12, 25, 9) => [ "Day 1 · Christmas Day 🎄", "Day 1 of 12 · Christmas Day" ]
    }.each do |time, (badge, kicker)|
      travel_to(time) do
        get christmas_path
        assert_select ".xm-head .xm-kicker", text: badge
        assert_select ".xm-card-kicker", text: kicker
        assert_no_match(/\d+ days to Christmas/, css_select(".xm-card").text) unless time.day < 14
        card = JSON.parse(css_select("[data-controller=christmas]").first["data-christmas-card-value"])
        assert_no_match(/days to Christmas/, card["bandKicker"])
      end
    end
    travel_to(Time.utc(2026, 12, 14, 9)) do
      get christmas_path
      assert_no_match(/11 days to Christmas/, response.body)
    end
  end

  test "members can turn the two Christmas alerts off" do
    sign_in @member
    patch settings_notifications_path, params: { christmas_countdown: "0", email_notifications_enabled: "1" }
    assert @member.reload.card_dismissed?(Christmas2026::OPT_OUT_KEY)
    patch settings_notifications_path, params: { christmas_countdown: "1", email_notifications_enabled: "1" }
    assert_not @member.reload.card_dismissed?(Christmas2026::OPT_OUT_KEY)
  end
end
