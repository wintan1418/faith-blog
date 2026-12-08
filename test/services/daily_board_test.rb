# frozen_string_literal: true

require "test_helper"

# Today's leaders: one post a day from the Brethreign page, tagging the top
# finders, players and seed earners; nothing on a quiet day or a Friday.
class DailyBoardTest < ActiveSupport::TestCase
  setup do
    ENV["AI_MODERATION_STUB"] = "1"
    @owner = create_member("brethreign_owner")
    @page = Page.create!(name: "Brethreign", handle: "brethreign", category: "community", created_by: @owner, staff_override: true)
    @page.memberships.find_or_initialize_by(user: @owner).update!(role: :owner, status: :active, accepted_at: Time.current)
    @ada = create_member("ada_plays")
    @staff = create_member("staff_plays", role: :super_admin)
    @now = Time.utc(2026, 12, 10, 18) # a Thursday
  end
  teardown { ENV.delete("AI_MODERATION_STUB") }

  test "posts once, tags the winners, leaves staff off" do
    hunt = WordHunt.create!(title: "Test", size: 3, grid: "ABC\nDEF\nGHI", words: [])
    WordHuntFind.create!(word_hunt: hunt, user: @ada, word: "manna", created_at: @now - 2.hours)
    WordHuntFind.create!(word_hunt: hunt, user: @staff, word: "ark", created_at: @now - 2.hours)
    GameAttempt.create!(user: @ada, kind: :bible_quiz, score: 8, max_score: 10, played_at: @now - 1.hour)

    travel_to(@now) do
      post = DailyBoard.post!
      text = post.content.to_plain_text
      assert_match(/Today's leaders/, text)
      assert_match(/@ada_plays · 1 word\b/, text)
      assert_match(/@ada_plays · 8 points/, text)
      assert_no_match(/staff_plays/, text)
      assert_equal @page, post.page
      assert_not post.featured?
      assert @ada.notifications.mentioned.exists?(notifiable: post)
      assert_nil DailyBoard.post!, "one a day"
    end
  end

  test "a quiet day posts nothing; Fridays and days before the start are skipped" do
    travel_to(@now) { assert_nil DailyBoard.post! }
    hunt = WordHunt.create!(title: "Test", size: 3, grid: "ABC\nDEF\nGHI", words: [])
    friday = Time.utc(2026, 12, 11, 18)
    WordHuntFind.create!(word_hunt: hunt, user: @ada, word: "manna", created_at: friday - 1.hour)
    travel_to(friday) { assert_nil DailyBoard.post! }
    early = Time.utc(2026, 12, 8, 18)
    WordHuntFind.create!(word_hunt: hunt, user: @ada, word: "ark", created_at: early - 1.hour)
    travel_to(early) { assert_nil DailyBoard.post! }
    assert_equal 0, DailyLeaderboard.count
  end
end
