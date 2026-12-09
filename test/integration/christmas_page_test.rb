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
      assert_select "[data-testid=happening-christmas]", text: /Carols.*Song 1 of 5/m
      get christmas_path
      get feed_path
      assert_select "a[data-testid=happening-christmas]:not(.is-todo)"
    end
    travel_to(Time.utc(2026, 12, 14, 9)) do
      get feed_path
      assert_select "[data-testid=happening-christmas]", text: /12 Days.*Day 12/m
      assert_select "a[data-testid=happening-christmas].is-todo", 1, "a new day brings the dot back"
    end
    travel_to(Time.utc(2026, 12, 8, 9)) { get feed_path; assert_select "[data-testid=happening-christmas]", false }
    travel_to(Time.utc(2026, 12, 27, 9)) { get feed_path; assert_select "[data-testid=happening-christmas]", false }
  end

  test "members can turn the two Christmas alerts off" do
    sign_in @member
    patch settings_notifications_path, params: { christmas_countdown: "0", email_notifications_enabled: "1" }
    assert @member.reload.card_dismissed?(Christmas2026::OPT_OUT_KEY)
    patch settings_notifications_path, params: { christmas_countdown: "1", email_notifications_enabled: "1" }
    assert_not @member.reload.card_dismissed?(Christmas2026::OPT_OUT_KEY)
  end
end
