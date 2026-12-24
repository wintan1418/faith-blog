# frozen_string_literal: true

require "test_helper"

# Engagement: "Say hello to everyone" for members who haven't posted, the
# welcome team told about first breaths, and "Be the first to reply".
class FirstBreathEngagementTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper

  LONG = "Welcome! So glad you're here with us, say more about yourself"
  # Past their first week, so the feed shows these cards and not the first-day path.
  SEEN = { welcomed_at: Time.current, tour_completed_at: Time.current, onboarding_dismissed_at: Time.current,
           created_at: 8.days.ago }.freeze

  setup do
    ENV["AI_MODERATION_STUB"] = "1"
    @original_cache = Rails.cache
    Rails.cache = ActiveSupport::Cache::MemoryStore.new
    @room = Room.create!(name: "Hello Room", description: "x", is_public: true)
    @founder = create_member("fb_founder", role: :super_admin, **SEEN)
    @newbie = create_member("fb_newbie", **SEEN)
    @helper = create_member("fb_helper", welcome_team: true, **SEEN)
    @bystander = create_member("fb_bystander", **SEEN)
  end

  teardown do
    Rails.cache = @original_cache
    ENV.delete("AI_MODERATION_STUB")
  end

  def breathe(user, at: Time.current, room: @room, **attrs)
    Post.create!(user: user, room: room, title: nil, content: "Hello from #{user.username}", status: :published,
                 moderation_status: :approved, published_at: at, **attrs)
  end

  # ── Say hello card ─────────────────────────────────────────────────────

  test "members who haven't posted see the hello card with a prefilled introduction" do
    sign_in @newbie
    get feed_path
    assert_response :success
    assert_select ".eng-hello .cj-feed-title", text: /Say hello to everyone/
    assert_select ".eng-hello-go[data-composer-modal-prefill-param=?]", "Hi everyone! I'm ___ from ___, and I ___."
    assert_select ".eng-hello-chip", 3
  end

  test "the hello card goes once they've posted, or closed it" do
    breathe(@newbie)
    sign_in @newbie
    get feed_path
    assert_select ".eng-hello", 0

    sign_in @bystander
    @bystander.dismiss_card!(FeedController::FIRST_BREATH_CARD_KEY)
    get feed_path
    assert_select ".eng-hello", 0
  end

  # ── First breath + welcome team ────────────────────────────────────────

  test "a first breath is marked and the welcome team hears about it once" do
    post = perform_enqueued_jobs(only: FirstBreathWelcomeJob) { breathe(@newbie) }
    assert post.reload.first_breath?

    alerts = Notification.where(notification_type: :first_breath, notifiable: post)
    assert_equal [ @founder.id, @helper.id ].sort, alerts.pluck(:user_id).sort
    assert_not alerts.exists?(user_id: @bystander.id), "not on the team"
    assert_not alerts.exists?(user_id: @newbie.id), "never the poster"
    assert_match(/just posted for the first time\. Say welcome/, alerts.first.web_message)

    second = perform_enqueued_jobs(only: FirstBreathWelcomeJob) { breathe(@newbie) }
    assert_not second.reload.first_breath?
    assert_equal 2, Notification.where(notification_type: :first_breath).count, "only the first breath"
  end

  test "anonymous breaths and members who already posted don't count as first breaths" do
    breathe(@bystander, at: 3.days.ago)
    later = breathe(@bystander)
    anon = breathe(@newbie, anonymous: true)
    assert_not later.reload.first_breath?
    assert_not anon.reload.first_breath?
  end

  test "a team member gets at most DAILY_CAP first-breath alerts a day" do
    FirstBreathWelcomeJob::DAILY_CAP.times do |i|
      newcomer = create_member("fb_cap_#{i}", **SEEN)
      perform_enqueued_jobs(only: FirstBreathWelcomeJob) { breathe(newcomer) }
    end
    one_more = create_member("fb_cap_extra", **SEEN)
    perform_enqueued_jobs(only: FirstBreathWelcomeJob) { breathe(one_more) }

    assert_equal FirstBreathWelcomeJob::DAILY_CAP, Notification.where(user: @helper, notification_type: :first_breath).count
  end

  test "people who left the team or blocked the poster aren't alerted" do
    @helper.update!(welcome_team: false)
    MessageBlock.create!(blocker: @founder, blocked: @newbie)
    post = perform_enqueued_jobs(only: FirstBreathWelcomeJob) { breathe(@newbie) }
    assert post.reload.first_breath?
    assert_equal 0, Notification.where(notification_type: :first_breath).count
  end

  test "the first breath chip shows on the card" do
    perform_enqueued_jobs(only: FirstBreathWelcomeJob) { breathe(@newbie) }
    sign_in @bystander
    get feed_path
    assert_select ".eg-post-flag.is-first", text: /First breath/
  end

  test "joining the welcome team from the feed card and settings" do
    5.times { |i| breathe(@bystander, at: (i + 1).days.ago) }
    sign_in @bystander
    get feed_path
    assert_select "#eng-team-title", text: "Join the welcome team"

    patch settings_welcome_team_path, params: { welcome_team: "1" }
    assert @bystander.reload.welcome_team?
    get feed_path
    assert_select "#eng-team-title", 0

    patch settings_notifications_path, params: { email_notifications_enabled: "1", welcome_team: "0" }
    assert_not @bystander.reload.welcome_team?
  end

  # ── Seeds ──────────────────────────────────────────────────────────────

  test "welcoming someone on their first breath earns a bonus" do
    post = breathe(@newbie)
    assert post.reload.first_breath?
    sign_in @helper
    post post_comments_path(post), params: { comment: { content: LONG } }, as: :turbo_stream
    assert SeedEvent.exists?(user_id: @helper.id, kind: "welcome_reply")
  end

  test "the first reply to a breath that waited two hours earns a bonus, later ones don't" do
    waiting = breathe(@bystander, at: 3.hours.ago)
    fresh = breathe(@bystander, at: 10.minutes.ago)
    sign_in @helper
    post post_comments_path(waiting), params: { comment: { content: LONG } }, as: :turbo_stream
    post post_comments_path(fresh), params: { comment: { content: LONG } }, as: :turbo_stream
    assert_equal [ waiting.id ], SeedEvent.where(user_id: @helper.id, kind: "first_reply").pluck(:post_id)

    sign_in @founder
    post post_comments_path(waiting), params: { comment: { content: LONG } }, as: :turbo_stream
    assert_not SeedEvent.exists?(user_id: @founder.id, kind: "first_reply"), "only the first reply"
  end

  # ── Be the first to reply ─────────────────────────────────────────────

  test "the strip lists breaths 2h-48h old with no replies, never your own, blocked or hidden" do
    waiting = breathe(@bystander, at: 3.hours.ago)
    breathe(@bystander, at: 30.minutes.ago)                       # too fresh
    breathe(@bystander, at: 3.days.ago)                           # too old
    answered = breathe(@bystander, at: 4.hours.ago)
    Comment.create!(post: answered, user: @founder, content: LONG)
    breathe(@helper, at: 5.hours.ago)                             # the viewer's own
    held = breathe(@bystander, at: 6.hours.ago)
    held.update_columns(moderation_status: Post.moderation_statuses[:pending_review])
    blocked_author = create_member("fb_blocked", **SEEN)
    breathe(blocked_author, at: 7.hours.ago)
    MessageBlock.create!(blocker: @helper, blocked: blocked_author)
    private_room = Room.create!(name: "Private", description: "x", is_public: false)
    breathe(@bystander, at: 8.hours.ago, room: private_room)

    assert_equal [ waiting.id ], UnansweredBreaths.for(@helper).map(&:id)
  end

  test "first breaths lead the strip, then the longest waiting" do
    breathe(@bystander, at: 5.days.ago) # an old hand: their breaths aren't first breaths
    older = breathe(@bystander, at: 10.hours.ago)
    assert_not older.reload.first_breath?
    first = breathe(@newbie, at: 3.hours.ago)
    assert first.reload.first_breath?
    assert_equal [ first.id, older.id ], UnansweredBreaths.for(@helper).map(&:id)
  end

  test "the feed shows the strip with reply links" do
    waiting = breathe(@bystander, at: 3.hours.ago)
    3.times { |i| breathe(@founder, at: (i + 1).minutes.ago) }
    sign_in @helper
    get feed_path
    # The helper has never replied to anyone, so the strip is their way in.
    assert_select ".eng-wait-title", text: /Say hello to someone/
    assert_select ".eng-wait-reply[href=?]", post_path(waiting, anchor: "comment_form")

    Comment.create!(post: breathe(@founder, at: 1.minute.ago), user: @helper, content: "Welcome!")
    get feed_path
    assert_select ".eng-wait-title", text: /Be the first to reply/
  end
end
