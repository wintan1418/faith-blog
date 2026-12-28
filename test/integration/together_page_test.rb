# frozen_string_literal: true

require "test_helper"

# /together: the page, ticking days off on a visit, the Done button, the
# admin preview, the feed's chip and the alerts setting.
class TogetherPageTest < ActionDispatch::IntegrationTest
  setup do
    ENV["AI_MODERATION_STUB"] = "1"
    @me = create_member("together_page_me", welcomed_at: Time.current, tour_completed_at: Time.current)
  end
  teardown { ENV.delete("AI_MODERATION_STUB") }

  test "before 1 January the page is up and every door is shut" do
    travel_to Time.utc(2026, 12, 29, 12) do
      get together_path
      assert_response :success
      assert_select "span.tg-door.is-locked", count: 21
      assert_select ".tg-title", text: "Day 1 opens on 1 January"
    end
  end

  test "anyone can look; signed-out visitors are asked to join" do
    travel_to Time.utc(2027, 1, 4, 12) do
      get together_path
      assert_response :success
      assert_select "a.tg-door", count: 4
      assert_select "span.tg-door.is-locked", count: 17
      assert_select ".tg-title", text: "Reply to someone's breath"
      assert_select "a.tg-btn", text: "Join to take part"
    end
  end

  test "opening the page ticks off what you've done, then offers your card" do
    travel_to Time.utc(2027, 1, 1, 12) do
      sign_in @me
      get together_path
      assert_select "a.tg-btn[href=?]", new_post_path, text: "Breathe it"
      Post.create!(user: @me, kind: :breath, status: :published, content: "Trusting God for my family this year")
      get together_path
      assert_select "[data-testid=together-done]"
      assert_select "a.tg-door.is-done", count: 1
      card = JSON.parse(css_select("[data-controller=together-share]").first["data-together-share-card-value"])
      assert_equal 1, card["day"]
      assert_includes card["text"], "#21DaysTogether"
      assert_includes card["link"], "/together"
    end
  end

  test "Done for a day only you can tell us about" do
    travel_to Time.utc(2027, 1, 9, 12) do
      sign_in @me
      get together_path(day: 9)
      assert_select "[data-testid=together-mark-done]"
      post together_done_path(day: 9)
      assert_redirected_to together_path(day: 9, done: 1, anchor: "today")
      assert TogetherDay.exists?(user: @me, day: 9, how: "manual")
      post together_done_path(day: 4)
      assert_not TogetherDay.exists?(user: @me, day: 4), "a checked day can't be ticked by hand"
      post together_done_path(day: 12)
      assert_not TogetherDay.exists?(user: @me, day: 12), "not open yet"
    end
  end

  test "admins can preview a day before it opens; members can't" do
    travel_to Time.utc(2026, 12, 29, 12) do
      sign_in @me
      get together_path(preview: 5)
      assert_select "span.tg-door.is-locked", count: 21
      admin = create_member("together_admin", role: :admin, welcomed_at: Time.current, tour_completed_at: Time.current)
      sign_in admin
      get together_path(preview: 5)
      assert_select "a.tg-door", count: 5
      assert_select ".tg-title", text: Together.day(5).title
      assert_select ".tg-kicker", text: /Preview/
    end
  end

  test "the feed's Happening now chip waits for you, then shows a tick" do
    travel_to Time.utc(2027, 1, 1, 12) do
      sign_in @me
      get feed_path
      assert_select "a.hn-item.is-together.is-todo[href=?]", together_path(anchor: "today")
      assert_select "a.hn-item.is-together .hn-sub", text: "Day 1"
      Post.create!(user: @me, kind: :breath, status: :published, content: "Starting the year with God")
      get feed_path
      assert_select "a.hn-item.is-together:not(.is-todo) .hn-check"
      assert TogetherDay.exists?(user: @me, day: 1)
    end
  end

  test "the alerts can be switched off in settings" do
    sign_in @me
    patch settings_notifications_path, params: { together_alerts: "0", email_notifications_enabled: "1" }
    assert @me.reload.card_dismissed?(Together::OPT_OUT_KEY)
    patch settings_notifications_path, params: { together_alerts: "1", email_notifications_enabled: "1" }
    assert_not @me.reload.card_dismissed?(Together::OPT_OUT_KEY)
  end
end
