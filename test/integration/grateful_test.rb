# frozen_string_literal: true

require "test_helper"

# #31DaysOfGrateful: one thing you're grateful for each day of December,
# posted to the feed, with a streak, badges and a card to share.
class GratefulTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    @me = create_member("thankful_one", welcomed_at: Time.current, tour_completed_at: Time.current)
  end

  test "31 prompts, written for everyone" do
    assert_equal 31, Gratitude.prompts.size
    assert Gratitude.prompts.all?(&:present?)
  end

  test "anyone can see the page; days after today are shut" do
    travel_to Time.zone.local(2026, 12, 3, 12) do
      get grateful_path
      assert_response :success
      assert_select "a.gr-day", count: 3
      assert_select "span.gr-day.is-locked", count: 28
      assert_select ".gr-prompt", text: Gratitude.prompt(3)
      assert_select "a.gr-btn", text: "Join Brethreign free"
      assert_select "meta[property='og:image'][content$='/og/grateful/grateful.jpg']"
    end
  end

  test "posting a thanks makes a breath, a streak and the share card" do
    travel_to Time.zone.local(2026, 12, 2, 12) do
      sign_in @me
      post grateful_path, params: { day: 1, body: "I'm grateful for my sister's phone calls" }
      post grateful_path, params: { day: 2, body: "a quiet morning" }
      assert_redirected_to grateful_path(day: 2, posted: 1, anchor: "today")

      entries = GratitudeEntry.where(user: @me).order(:day)
      assert_equal [ 1, 2 ], entries.map(&:day)
      assert_equal "my sister's phone calls", entries.first.post.content.to_plain_text[/grateful for (.*)\z/, 1]
      assert_includes entries.last.post.content.to_plain_text, "Day 2 of #31DaysOfGrateful"

      get grateful_path(day: 2)
      assert_select ".gr-pill", text: /2 days in a row/
      card = JSON.parse(css_select("[data-grateful-share-card-value]").first["data-grateful-share-card-value"])
      assert_equal [ 1, 2 ], card["days"]
      assert_equal 2, card["streak"]
      assert_includes card["link"], "/grateful"
      assert_match(/\ADay 2 of #31DaysOfGrateful 🙏 I'm grateful for a quiet morning/, card["share_text"])
    end
  end

  test "one thanks per day, and no future days" do
    travel_to Time.zone.local(2026, 12, 2, 12) do
      sign_in @me
      post grateful_path, params: { day: 2, body: "family" }
      assert_no_difference -> { GratitudeEntry.count } do
        post grateful_path, params: { day: 2, body: "again" }
      end
      assert_no_difference -> { GratitudeEntry.count } do
        post grateful_path, params: { day: 9, body: "the future" }
      end
      assert_equal [ 2 ], GratitudeEntry.where(user: @me).pluck(:day), "a future day falls back to today, which is done"
    end
  end

  test "a week of thanks earns the badge" do
    travel_to Time.zone.local(2026, 12, 7, 12) do
      sign_in @me
      1.upto(7) { |d| post grateful_path, params: { day: d, body: "day #{d}" } }
      assert UserBadge.exists?(user: @me, slug: "grateful_7")
      assert_not UserBadge.exists?(user: @me, slug: "grateful_31")
    end
  end

  test "the wall shows only thanks that passed moderation" do
    travel_to Time.zone.local(2026, 12, 2, 12) do
      ok = GratitudeEntry.post!(user: @me, day: 2, body: "clean water")
      hidden = GratitudeEntry.post!(user: create_member("held_one"), day: 2, body: "something held")
      hidden.post.update_columns(moderation_status: Post.moderation_statuses[:blocked])
      get grateful_path
      assert_select ".gr-note", text: /clean water/
      assert_select ".gr-note", text: /something held/, count: 0
      assert ok.post.published?
    end
  end

  test "the feed's Happening now row: Grateful waits for you, then shows a tick" do
    travel_to Time.zone.local(2026, 12, 2, 12) do
      sign_in @me
      get feed_path
      assert_select "[data-testid=happening-now]" do
        assert_select "a.hn-item.is-grateful.is-todo[href=?]", grateful_path(anchor: "today")
        assert_select "a.hn-item.is-grateful .hn-sub", text: "Day 2"
        assert_select "a.hn-item.is-advent[href=?]", advent_path(day: 2)
        assert_select "a.hn-item.is-give", count: 0, msg: "giving lives in the top bar, not here"
      end
      GratitudeEntry.post!(user: @me, day: 2, body: "family")
      get feed_path
      assert_select "a.hn-item.is-grateful:not(.is-todo) .hn-check"
    end
    travel_to Time.zone.local(2027, 1, 3, 12) do
      get feed_path
      assert_select "[data-testid=happening-now]", count: 0
    end
  end
end
