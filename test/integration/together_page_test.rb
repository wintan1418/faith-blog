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
      assert_select "[data-testid=together-teaser] .tg-title", text: "Day 1 opens on 1 January"
      assert_select "[data-testid=together-teaser] .tg-count-num", text: "3"
      assert_select "[data-testid=together-pill]", text: "3 days to go"
      assert_select "[data-testid=together-next-1]", text: /Start with God/
      assert_select "[data-testid=together-today]", count: 0
      assert_select "a.tg-btn", text: "Join to take part"
    end
  end

  test "signed in before 1 January: the countdown offers a way to bring a friend" do
    travel_to Time.utc(2026, 12, 31, 12) do
      sign_in @me
      get together_path
      assert_select "[data-testid=together-pill]", text: "Starts tomorrow"
      card = JSON.parse(css_select("[data-testid=together-teaser] [data-controller=together-share]").first["data-together-share-card-value"])
      assert_includes card["link"], "ref=#{@me.username}"
      assert_select "[data-testid=together-invite]"
    end
  end

  test "after the 21st it looks back, with every door still open" do
    travel_to Time.utc(2027, 1, 25, 12) do
      sign_in @me
      Together.mark!(@me, 1, how: "auto")
      Together.mark!(@me, 2, how: "auto")
      get together_path
      assert_select "[data-testid=together-pill]", text: "All 21 open"
      assert_select "[data-testid=together-wrap] .tg-count-num", text: "2"
      assert_select "[data-testid=together-today]", count: 0
      assert_select "a.tg-door", count: 21
      assert_select "a.tg-door.is-done", count: 2
      assert_select "a.tg-door.is-missed", count: 19
      get together_path(day: 9)
      assert_select "[data-testid=together-today] .tg-title", text: Together.day(9).title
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

  test "opening the page ticks off what you've done, then shows the Done screen and your card" do
    travel_to Time.utc(2027, 1, 1, 12) do
      sign_in @me
      get together_path
      assert_select "a.tg-btn[href=?]", new_post_path, text: /Breathe it/
      assert_select "[data-testid=together-pill]", text: "Day 1 of 21"
      Post.create!(user: @me, kind: :breath, status: :published, content: "Trusting God for my family this year")
      get together_path
      assert_select "[data-testid=together-finish]" do
        assert_select ".tg-label", text: "Day 1 of 21 · Done"
        assert_select ".tg-finish-title", text: /God first\..*Then the year\./m
        assert_select ".tg-mini.is-faith"
        assert_select "[data-testid=together-share]", text: /Share my card/
        assert_select "[data-testid=together-share-whatsapp]"
        assert_select "[data-testid=together-share-x]"
        assert_select "[data-testid=together-share-copy]"
      end
      card = JSON.parse(css_select("[data-controller=together-share]").first["data-together-share-card-value"])
      assert_equal 1, card["day"]
      assert card["faith"]
      assert_equal [ 1 ], card["days"]
      assert_includes card["text"], "#21DaysTogether"
      assert_includes card["link"], "/together"
      assert_includes card["link"], "ref=#{@me.username}"

      # Coming back later: the page, with today's card done and the share kit on it.
      get together_path
      assert_select "[data-testid=together-finish]", count: 0
      assert_select "[data-testid=together-done]", text: /God first\./
      assert_select "a.tg-door.is-done", count: 1
      assert_select "[data-testid=together-today] [data-testid=together-share]"
    end
  end

  test "the doors: done, today, faith days, missed days still open, the rest locked" do
    travel_to Time.utc(2027, 1, 9, 12) do
      sign_in @me
      Together.mark!(@me, 1, how: "auto")
      get together_path
      assert_select "a.tg-door.is-done[data-testid=together-door-1]"
      assert_select "a.tg-door.is-today[data-testid=together-door-9]"
      assert_select "a.tg-door.is-missed", count: 7
      assert_select "span.tg-door.is-locked", count: 12
      faith = Together.days.select(&:faith?).map(&:number)
      assert_equal [ 1, 7, 11, 17, 21 ], faith
      assert_select ".tg-door.is-faith", count: faith.size
      assert_select ".tg-week .tg-label", text: "Week 2 · Step out"
      assert_select "[data-testid=together-next-10]"
      assert_select "[data-testid=together-next-11]"
      assert_select "[data-testid=together-mine]", text: "1 done · 0-day streak"
      assert_select "[data-testid=together-people]", text: "1 person in"
    end
  end

  test "Day 3 shows how many of the five you've added" do
    travel_to Time.utc(2027, 1, 3, 12) do
      sign_in @me
      2.times { |i| Follow.create!(follower: @me, following: create_member("together_friend_#{i}")) }
      get together_path
      assert_select "[data-testid=together-progress]", text: /2 of 5/
      assert_select "[data-testid=together-progress]", text: /3 more and today ticks itself/
      assert_select "[data-testid=together-progress] .tg-face.is-empty", count: 3
    end
  end

  test "Day 13 opens the Status composer with the Win card chosen" do
    assert_equal "/statuses/new?card=win", Together.path_for(Together.day(13))
    sign_in @me
    get new_status_path(card: "win")
    assert_response :success
    assert_select "input[name='status[card]'][value=win]"
    assert_select "textarea[name='status[body]']", text: "Win of the week: "
    assert_select "input[name='status[background]'][value=mint][checked]"
    get new_status_path(card: "nonsense")
    assert_select "input[name='status[card]'][value=win]", count: 0
  end

  test "the card's gold line leaves out the closing Join me" do
    assert_equal "I replied to someone's breath today. A few kind words go a long way.", Together.card_line(Together.day(4))
    assert_equal "I'm following and connecting with 5 new people today.", Together.card_line(Together.day(3))
    Together.days.each do |d|
      assert_equal 2, d.done_lines.size, "day #{d.number} needs two Done lines"
      assert_no_match(/\u2014/, ([ d.title, d.why, d.share ] + d.done_lines).join(" "), "no em dashes")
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
      follow_redirect!
      assert_select "[data-testid=together-finish] .tg-finish-title", text: /Card shared\./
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
      assert_select "[data-testid=together-pill]", text: "Preview · Day 5 of 21"
    end
  end

  test "the feed shows 21 Days as a pulsing circle, then a tick once it's done" do
    travel_to Time.utc(2027, 1, 1, 12) do
      sign_in @me
      get feed_path
      assert_select "a.hn-item.is-together.is-todo[href=?]", together_path(anchor: "today") do
        assert_select ".hn-num", text: "1"
        assert_select ".hn-label", text: "21 Days"
      end
      assert_select "a.hn-pill.is-together.is-todo", count: 1
      assert_select "[data-testid=together-moved]", minimum: 1
      assert_select "a.tgf", count: 0
      Post.create!(user: @me, kind: :breath, status: :published, content: "Starting the year with God")
      get feed_path
      assert_select "a.hn-item.is-together.is-todo", count: 0
      assert_select "a.hn-item.is-together .hn-check"
      assert_select "a.hn-item.is-together .hn-sub", text: "Day 1 done"
      assert TogetherDay.exists?(user: @me, day: 1)
      post dismissals_path, params: { key: "together-moved-2027" }
      get feed_path
      assert_select "[data-testid=together-moved]", count: 0
    end
  end

  test "the feed's circle only shows while it runs, or for admins with together_preview" do
    travel_to Time.utc(2026, 12, 29, 12) do
      sign_in @me
      get feed_path(together_preview: 3)
      assert_select "a.hn-item.is-together", count: 0
      admin = create_member("together_feed_admin", role: :admin, welcomed_at: Time.current, tour_completed_at: Time.current)
      sign_in admin
      get feed_path(together_preview: 3)
      assert_select "a.hn-item.is-together[href=?] .hn-num", together_path(anchor: "today", preview: 3), text: "3"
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
