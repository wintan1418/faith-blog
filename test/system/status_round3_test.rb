# frozen_string_literal: true

require "application_system_test_case"

# Status round 3 in the browser: the prayer card in Messages, "I'm praying"
# and quick replies in the viewer, the Read the chapter chip, and insights
# on your own status.
class StatusRound3SystemTest < ApplicationSystemTestCase
  include Warden::Test::Helpers

  SEEN = { welcomed_at: Time.current, tour_completed_at: Time.current, onboarding_dismissed_at: Time.current }.freeze

  setup do
    ENV["AI_MODERATION_STUB"] = "1"
    @author = create_member("sr3s_author", **SEEN)
    @friend = create_member("sr3s_friend", **SEEN)
    ConnectionRequest.insert!({ sender_id: @friend.id, receiver_id: @author.id, status: ConnectionRequest.statuses[:accepted],
                                created_at: Time.current, updated_at: Time.current })
    page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride", width: 390, height: 844, deviceScaleFactor: 2, mobile: true)
  end

  teardown do
    Warden.test_reset!
    ENV.delete("AI_MODERATION_STUB")
  end

  def no_sideways_scroll!
    assert page.evaluate_script("document.documentElement.scrollWidth <= window.innerWidth + 1"), "page scrolls sideways"
  end

  test "pray from the card in Messages, and it folds away" do
    ask = @author.statuses.create!(kind: :text, body: "Please pray for me: my exams on Monday.", background: "evergreen", card: "pray")
    login_as @friend, scope: :user
    visit conversations_path
    assert_selector "[data-testid=status-prayer-request]", text: "asked for prayer"
    no_sideways_scroll!
    find("[data-testid=status-pray]").click
    assert_selector "[data-testid=status-pray]", text: "Praying"
    assert_no_selector "[data-testid=status-prayer-request]", wait: 4
    assert StatusReaction.exists?(status: ask, user: @friend, kind: "prayed")
  end

  test "a prayer request in the viewer: one big I'm praying, with the count" do
    ask = @author.statuses.create!(kind: :text, body: "Please pray for me", background: "evergreen", card: "pray")
    login_as @friend, scope: :user
    visit status_viewer_path(@author.username)
    assert_selector "[data-testid=status-card-label]", text: "Prayer request"
    assert_selector "[data-testid=status-praying]", text: "Be the first to pray"
    assert_no_selector "[data-testid=status-quick-replies]"
    find("[data-testid=status-pray-btn]").click
    assert_selector "[data-testid=status-pray-btn].is-on", text: "You're praying"
    assert_selector "[data-testid=status-praying]", text: "You're praying for them"
    assert StatusReaction.exists?(status: ask, user: @friend, kind: "prayed")
  end

  test "quick replies fit the status and send in one tap; a verse links to its chapter" do
    s = @author.statuses.create!(kind: :text, body: "Be still, and know. Psalm 46:10", background: "sunrise", card: "verse")
    login_as @friend, scope: :user
    visit status_viewer_path(@author.username)
    assert_selector "[data-testid=status-verse]", text: "Psalm 46:10 · Read the chapter"
    within("[data-testid=status-quick-replies]") { click_on "Needed this today" }
    assert_selector ".st-v-quick-btn.is-sent", text: "Needed this today"
    assert_equal "Needed this today", Message.where(status_id: s.id).last&.body
    no_sideways_scroll!
  end

  test "insights on your own status, with Post as breath" do
    s = @author.statuses.create!(kind: :text, body: "Grace upon grace", background: "mint")
    StatusView.create!(status: s, viewer: @friend)
    login_as @author, scope: :user
    visit status_viewer_path(@author.username)
    find("[data-testid=status-seen-by]").click
    within("[data-testid=status-insights]") { assert_selector ".st-v-stat.is-hi", text: /1\s*View\z/ }
    assert_selector ".st-v-expiry", text: "Disappears in"
    assert_selector ".st-v-person-name", text: @friend.display_name
    find("[data-testid=status-post-as-breath]").click
    assert_current_path new_post_path, ignore_query: true
  end
end
