# frozen_string_literal: true

require "application_system_test_case"

# The Daily Bible card in a real browser: pick a plan in the sheet, tick
# today off, watch the streak grow, pray the chapter's prayer and put the
# card away for the day.
class DailyBibleCardTest < ApplicationSystemTestCase
  include Warden::Test::Helpers

  setup do
    @member = create_member("card_reader", welcomed_at: Time.current, seen_release_id: Announcement.maximum(:id).to_i,
                                           tour_completed_at: Time.current, onboarding_dismissed_at: Time.current)
    login_as @member, scope: :user
  end

  teardown { Warden.test_reset! }

  test "choose a plan, read, see the streak, pray, and hide the card until tomorrow" do
    habit = BibleHabit.for(@member)
    habit.update_columns(current_streak: 4, longest_streak: 4, last_read_on: habit.today - 1)

    visit feed_path
    within("#daily_bible_card.is-folded") do
      assert_text "Today's reading"
      assert_text "John 1"
      assert_text "4-day streak"
      find("button[aria-label='Daily Bible settings']").click
    end

    within("dialog.db-sheet[open]") do
      find("label.db-plan", text: "The Gospels in 89 days").click
      click_on "Save"
    end
    # Saving re-renders the card over the network; CI machines can take a few seconds.
    assert_selector "#daily_bible_card .db-mini-text", text: "Matthew 1", wait: 10
    assert_equal "gospels-89", habit.reload.plan_slug

    within("#daily_bible_card") { find("button[aria-label='Open the full Daily Bible card']").click }
    assert_selector "#daily_bible_card.is-open .db-passage-ref", text: "Matthew 1", wait: 10

    within("#daily_bible_card") { click_on "I've read it" }
    assert_selector "#daily_bible_card.is-done", text: "Read today"
    assert_selector "#daily_bible_card", text: "5-day streak"
    assert_selector "#daily_bible_card", text: "Next: Matthew 2"
    assert_selector ".seed-toast", text: "+#{Seeds.points_for('bible_read')} seeds", wait: 5
    assert_equal 5, habit.reload.current_streak

    # "Read your Bible, pray every day": the prayer opens straight away.
    within("dialog.db-prayer-sheet[open]") do
      assert_text(/Pray it · Matthew 1/i)
      assert_text "Lord, I have read Matthew 1"
      click_on "Amen"
    end
    assert_selector "#daily_bible_card.is-done", text: "Read & prayed today"
    assert_no_selector "dialog[open]"
    assert habit.reload.prayed_today?

    within("#daily_bible_card") { click_on "Hide until tomorrow" }
    assert_no_selector ".db-card"
    visit feed_path
    assert_no_selector ".db-card"
  end

  # 23:30 UTC is 00:30 the next day in Lagos: the card, the read and the
  # streak all go by the member's Lagos day, not the server's UTC one.
  test "just after Lagos midnight (23:30 UTC) the card counts the new Lagos day" do
    travel_to Time.utc(2026, 12, 4, 23, 30)
    habit = BibleHabit.for(@member)
    assert_equal Date.new(2026, 12, 5), habit.today
    habit.update_columns(current_streak: 4, longest_streak: 4, last_read_on: Date.new(2026, 12, 4))

    visit feed_path
    assert_selector "#daily_bible_card.is-folded .db-mini-text", text: "John 1"
    assert_selector "#daily_bible_card", text: "4-day streak"

    within("#daily_bible_card") { find("button[aria-label='Daily Bible settings']").click }
    within("dialog.db-sheet[open]") do
      find("label.db-plan", text: "The Gospels in 89 days").click
      click_on "Save"
    end
    assert_selector "#daily_bible_card .db-mini-text", text: "Matthew 1", wait: 10
    assert_equal "Africa/Lagos", habit.reload.time_zone

    within("#daily_bible_card") { find("button[aria-label='I\\'ve read it']").click }
    assert_selector "#daily_bible_card.is-done", text: "5-day streak"
    assert_equal Date.new(2026, 12, 5), @member.bible_reading_days.sole.read_on
    assert_equal 5, habit.reload.current_streak
  end

  test "share what I read from a chapter: pick a verse, add a note, post, and follow the card back to the chapter" do
    ScriptureVerse.insert_all((1..5).map { |v| { translation: "kjv", book: 43, chapter: 1, verse: v, text: "John one verse #{v}." } })
    ChapterPrayer.create!(slug: "john-1", reference: "John 1", version: ChapterPrayer::VERSION,
                          burden: "John 1 calls us to worship Jesus as the Word made flesh and to walk in his light today.",
                          points: [ { "kind" => "praise", "text" => "Praise Jesus as the Word who was with God.", "reference" => "John 1:1" },
                                    { "kind" => "intercession", "text" => "Pray for those still walking in darkness.", "reference" => "John 1:5" },
                                    { "kind" => "application", "text" => "Point someone to Jesus today.", "reference" => "John 1:3" } ],
                          key_verses: [ "John 1:5" ], verses: [ "John 1:5" ], themes: [ "Word", "Light" ],
                          body: "Lord, I worship you as the Word. Amen.", generated_at: Time.current)

    visit scripture_page_path("john-1")
    within("#daily_bible_bar_end") { click_on "I've read it" }
    within("#daily_bible_bar_end") do
      assert_selector "li.db-point", count: 3
      find("a.db-point-ref", text: "John 1:5").click
    end
    # The jump is a same-page anchor; give the browser a moment to update the hash.
    hash = nil
    10.times { hash = page.evaluate_script("window.location.hash"); break if hash == "#v5"; sleep 0.1 }
    assert_equal "#v5", hash
    # The page scrolls smoothly to the verse; a click aimed while it is still
    # moving can land beside the button. Wait for the scroll to stop.
    still = 0
    last = nil
    50.times do
      y = page.evaluate_script("window.scrollY")
      still = y == last ? still + 1 : 0
      break if still >= 3

      last = y
      sleep 0.05
    end

    within("#daily_bible_bar_end") { click_on "Share what I read" }
    within("dialog.db-share-sheet[open]") do
      assert_selector "select[name=verse]"
      assert_text "“John one verse 5.”"
      fill_in "note", with: "Light wins."
      click_on "Post to feed"
    end
    assert_selector "[data-testid=reading-card] .rc-verse", text: "John one verse 5."
    assert_selector "[data-testid=reading-card] .rc-note", text: "Light wins."
    assert_selector "[data-testid=reading-card] .rc-burden-text", text: /Word made flesh/

    find("a[data-testid=reading-card-read]").click
    assert_current_path scripture_page_path("john-1")
  end

  test "turn the Daily Bible off on the feed from its settings" do
    visit feed_path
    within("#daily_bible_card") { find("button[aria-label='Daily Bible settings']").click }
    within("dialog.db-sheet[open]") do
      find("label.db-segment-option", text: "Off").click
      click_on "Save"
    end
    assert_no_selector ".db-card"
    visit feed_path
    assert_no_selector ".db-card"
    assert_equal "off", BibleHabit.for(@member.reload).feed_card
  end
end
