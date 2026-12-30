# frozen_string_literal: true

require "test_helper"
require "minitest/mock"

# Every way a breath goes live, and the follow-on steps each one runs, in
# order: followers' fan-out, the series alert, the author's streak and seeds,
# the first-breath welcome, the live "New posts" marker and search indexing
# (plus the AI gate the save callbacks start). Written before the publish
# steps moved into Post::Publication, so the paths can't drift apart unseen.
class PostPublicationPathsTest < ActionDispatch::IntegrationTest
  setup do
    ENV["AI_MODERATION_STUB"] = "1"
    pw = "Pw-#{SecureRandom.hex(8)}"
    @author = User.create!(username: "pub_author", email: "pub_author@example.com", password: pw)
    @admin = User.create!(username: "pub_admin", email: "pub_admin@example.com", password: pw, role: :admin)
    @series = Series.create!(user: @author, title: "Pub series", slug: "pub-series-#{SecureRandom.hex(3)}")
  end

  teardown do
    ENV.delete("AI_MODERATION_STUB")
  end

  # Runs the block with each publish side effect replaced by an entry in the log.
  def side_effects
    log = []
    series_alert = Object.new
    series_alert.define_singleton_method(:perform_later) { |id| log << [ :series_alert, id ] }
    stubs = [
      [ BreathFanoutJob, :perform_later, ->(id) { log << [ :fanout, id ] } ],
      [ SeriesPartAlertJob, :set, ->(**) { series_alert } ],
      [ Seeds, :breath_published, ->(post, streak_bumped:) { log << [ :seeds, post.id, streak_bumped ] } ],
      [ FirstBreathWelcomeJob, :perform_later, ->(id) { log << [ :welcome, id ] } ],
      [ AiModerationGateJob, :perform_later, ->(id, **opts) { log << [ :ai_gate, id, opts ] } ],
      [ Turbo::StreamsChannel, :broadcast_prepend_to, ->(stream, **) { log << [ :feed_marker ] if stream == "feed:public" } ],
      [ IndexNow, :enabled?, true ],
      [ SearchIndexing, :queue, ->(_urls, source:) { log << [ :search, source ] } ]
    ]
    nest = stubs.reverse.inject(-> { yield }) do |inner, (target, name, value)|
      -> { target.stub(name, value) { inner.call } }
    end
    nest.call
    log
  end

  def live_post(**attrs)
    Post.create!({ user: @author, title: "Pub breath", content: "Body of the breath", status: :published,
                   moderation_status: :approved }.merge(attrs))
  end

  test "created live: the save callbacks run every step" do
    post = nil
    log = side_effects { post = live_post(series: @series) }

    assert_equal [
      [ :search, "Post" ],
      [ :ai_gate, post.id, {} ],
      [ :fanout, post.id ],
      [ :seeds, post.id, true ],
      [ :welcome, post.id ],
      [ :feed_marker ],
      [ :series_alert, post.id ]
    ], log
    assert post.reload.first_breath?
    assert_equal 1, @author.reload.current_breath_streak
  end

  test "created held: nothing goes out yet" do
    log = side_effects { live_post(moderation_status: :pending_review) }

    assert_equal [], log
  end

  test "a draft published later: the save callbacks run every step" do
    post = live_post(status: :draft, series: @series)
    log = side_effects { post.update!(status: :published) }

    assert_equal [
      [ :search, "Post" ],
      [ :ai_gate, post.id, {} ],
      [ :fanout, post.id ],
      [ :seeds, post.id, true ],
      [ :welcome, post.id ],
      [ :feed_marker ],
      [ :series_alert, post.id ]
    ], log
  end

  test "released by the AI gate's decision: Publication#released!" do
    post = live_post(moderation_status: :pending_review, series: @series)
    log = side_effects { assert post.apply_moderation_decision!(:allow) }

    assert_equal [
      [ :fanout, post.id ],
      [ :series_alert, post.id ],
      [ :seeds, post.id, true ],
      [ :welcome, post.id ],
      [ :feed_marker ],
      [ :search, "Post" ]
    ], log
    assert post.reload.first_breath?
  end

  test "held by the AI gate's decision: nothing goes out" do
    post = live_post(moderation_status: :pending_review)
    log = side_effects { post.apply_moderation_decision!(:hold) }

    assert_equal [], log
  end

  test "the scheduled publisher: same steps as a moderation release" do
    post = live_post(status: :scheduled, scheduled_for: 1.minute.ago, published_at: nil, series: @series)
    log = side_effects { ScheduledPostPublisherJob.new.perform }

    assert post.reload.published?
    assert_equal [
      [ :fanout, post.id ],
      [ :series_alert, post.id ],
      [ :seeds, post.id, true ],
      [ :welcome, post.id ],
      [ :feed_marker ],
      [ :search, "Post" ]
    ], log
  end

  test "the scheduled publisher holding a breath: nothing goes out" do
    post = live_post(status: :scheduled, scheduled_for: 1.minute.ago, published_at: nil)
    verdict = Ai::Moderation::PostGatekeeper::Verdict.new(decision: :hold, reason: "stubbed")
    log = Ai::Moderation::PostGatekeeper.stub(:call, verdict) do
      side_effects { ScheduledPostPublisherJob.new.perform }
    end

    assert post.reload.moderation_pending_review?
    assert_equal [], log
  end

  # Today a moderator's release runs only the fan-out and the streak: no
  # series alert, first-breath welcome, feed marker or search indexing.
  test "a moderator releasing a held breath: fan-out and streak" do
    post = live_post(moderation_status: :pending_review, series: @series)
    sign_in @admin
    log = side_effects { post release_post_admin_moderation_reviews_path, params: { post_id: post.id } }

    assert_redirected_to admin_moderation_reviews_path
    assert post.reload.moderation_approved?
    assert_equal [ [ :fanout, post.id ], [ :seeds, post.id, true ] ], log
  end

  test "a moderator releasing a held draft: streak only, no fan-out" do
    post = live_post(status: :draft, moderation_status: :pending_review)
    sign_in @admin
    log = side_effects { post release_post_admin_moderation_reviews_path, params: { post_id: post.id } }

    assert post.reload.moderation_approved?
    assert_equal [ [ :seeds, post.id, true ] ], log
  end

  test "a moderator approving through a review: same as the release button" do
    post = live_post(moderation_status: :pending_review)
    review = AiModerationReview.create!(reviewable: post, user: @author, status: :pending)
    sign_in @admin
    log = side_effects do
      post decide_admin_moderation_review_path(review), params: { decision: "approve" }
    end

    assert post.reload.moderation_approved?
    assert_equal [ [ :fanout, post.id ], [ :seeds, post.id, true ] ], log
  end
end
