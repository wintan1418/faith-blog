# frozen_string_literal: true

require "test_helper"

# The feed brings unanswered breaths up, invites the first reply, and keeps
# each Page to its daily share so members' breaths are not buried.
class FeedEngagementTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    @me = create_member("engaged_reader", welcomed_at: Time.current, tour_completed_at: Time.current)
    @author = create_member("waiting_author", welcomed_at: Time.current, tour_completed_at: Time.current)
  end

  test "a waiting breath is ordered ahead of a newer one that already has replies" do
    now = Time.current
    entries = [
      { kind: :post, id: 1, at: now - 1.hour, author_id: 10, waiting: false },
      { kind: :post, id: 2, at: now - 5.hours, author_id: 11, waiting: true },
      { kind: :post, id: 3, at: now - 9.hours, author_id: 12, waiting: true }
    ]
    assert_equal [ 2, 1, 3 ], FeedMix.call(entries, seed: "x").map { |e| e[:id] }
    assert_equal [ 1, 2, 3 ], FeedMix.call(entries.map { |e| e.merge(waiting: false) }, seed: "x").map { |e| e[:id] }
  end

  test "an unanswered breath invites the first reply, until someone replies" do
    post = breath_by(@author, "Anyone else learning to rest?")
    sign_in @me
    get feed_path
    assert_response :success
    assert_select "##{dom_id(post)} [data-testid=first-reply-prompt]", text: /Be the first/

    Comment.create!(post: post, user: @me, content: "Yes, me too.")
    get feed_path
    assert_select "##{dom_id(post)} [data-testid=first-reply-prompt]", 0
  end

  test "nobody is asked to be first to reply to their own breath" do
    post = breath_by(@me, "My own thought")
    sign_in @me
    get feed_path
    assert_select "##{dom_id(post)} [data-testid=first-reply-prompt]", 0
  end

  test "a member who has never replied sees the strip first, as their way in" do
    breath_by(@author, "Waiting two hours", at: 3.hours.ago)
    sign_in @me
    get feed_path
    assert_select "[data-testid=unanswered-strip].is-first-reply h2", text: /Say hello to someone/

    Comment.create!(post: breath_by(@author, "Another one"), user: @me, content: "Hello!")
    get feed_path
    assert_select "[data-testid=unanswered-strip].is-first-reply", 0
  end

  test "a Page posts once a day; the Briefing has two editions" do
    create_member("page_boss", role: :super_admin)
    assert BotPages.post!(:didyouknow, title: "One", html: "<div>1</div>", tags: "did you know")
    assert_nil BotPages.post!(:didyouknow, title: "Two", html: "<div>2</div>", tags: "did you know")
    assert BotPages.post!(:briefing, title: "Morning", html: "<div>m</div>", tags: "briefing")
    assert BotPages.post!(:briefing, title: "Evening", html: "<div>e</div>", tags: "briefing")
    assert_nil BotPages.post!(:briefing, title: "Extra", html: "<div>x</div>", tags: "briefing")
    travel_to 1.day.from_now do
      assert BotPages.post!(:didyouknow, title: "Tomorrow", html: "<div>3</div>", tags: "did you know")
    end
  end

  test "a post shows its date for the reader's own time zone, and tidy hashtags" do
    post = breath_by(@author, "Dated")
    post.update!(tag_list: "remote ai work, faith")
    get post_path(post)
    assert_select "time[data-controller=local-time][data-local-time-format-value=date][datetime]"
    assert_select "a.post-hashtag", text: "#RemoteAiWork"
    assert_select "a.post-hashtag", text: "#faith"
  end

  test "a day's thanks is gathered into one card and left out of the feed itself" do
    travel_to Time.zone.local(2026, 12, 15, 12) do
      entry = GratitudeEntry.post!(user: @author, day: 15, body: "a quiet morning")
      ordinary = breath_by(@author, "An ordinary breath")
      sign_in @me
      get feed_path
      assert_response :success
      assert_select "##{dom_id(ordinary)}"
      assert_select "##{dom_id(entry.post)}", 0
      assert_select "[data-testid=grateful-card] h2", text: /1 person gave thanks today/
      assert_select "[data-testid=grateful-card] .gft-text", text: /is grateful for a quiet morning/
      assert_select "[data-testid=grateful-card] a[href='#{grateful_path(anchor: "today")}']", text: "Add yours"

      GratitudeEntry.post!(user: @me, day: 15, body: "good friends")
      get feed_path
      assert_select "[data-testid=grateful-card] h2", text: /2 people gave thanks today/
      assert_select "[data-testid=grateful-card] a", text: "Add yours", count: 0
      assert_not_includes UnansweredBreaths.new(@me).candidate_ids, entry.post_id
    end
  end

  test "outside December there is no gratitude card" do
    travel_to Time.zone.local(2027, 1, 10, 12) do
      breath_by(@author, "January breath")
      sign_in @me
      get feed_path
      assert_select "[data-testid=grateful-card]", 0
    end
  end

  private

  def breath_by(user, text, at: Time.current)
    Post.create!(user: user, kind: :breath, status: :published, content: "<div>#{text}</div>", published_at: at, created_at: at)
  end
end
