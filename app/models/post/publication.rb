# frozen_string_literal: true

# What follows once a breath is live on the feed, in one place: followers
# hear about it, so do its series' followers, the author's streak and seeds
# count it, a first breath gets its welcome, the live "New posts" marker
# drops, and search engines are told.
#
# A breath goes live one of three ways, and each runs its steps from here:
#   - by a save (created live, or a draft or schedule published with update):
#     Post's commit callbacks call the steps one at a time
#   - outside the save callbacks, with update_columns (the AI gate's
#     decision, the scheduled publisher): #released!
#   - by a moderator from the admin queue: #released_by_moderator!
class Post::Publication
  def initialize(post)
    @post = post
  end

  # The fire-once steps for a breath that just became publicly visible
  # without a save.
  def released!
    release_video_reel
    fan_out
    alert_series_followers if post.series_id
    credit_author
    announce_on_feed
    post.queue_for_search_engines(force: true)
  end

  # A moderator's release runs the fan-out (once the breath is published)
  # and counts the streak; nothing else.
  def released_by_moderator!
    fan_out if post.published?
    count_streak
  end

  # Followers hear about it (BreathFanoutJob).
  def fan_out
    BreathFanoutJob.perform_later(post.id)
  end

  # Followers of its series hear about a part (SeriesPartAlertJob).
  def alert_series_followers
    SeriesPartAlertJob.set(wait: SeriesPartAlertJob::DELAY).perform_later(post.id)
  end

  # The streak and seeds, then the first-breath welcome.
  def credit_author
    count_streak
    welcome_first_breath
  end

  def count_streak
    bumped = post.user&.bump_breath_streak!
    Seeds.breath_published(post, streak_bumped: bumped.present?)
  end

  # A member's first live breath gets a small "First breath" chip, and the
  # welcome team (FirstBreathWelcomeJob) hears about it so someone says hello
  # soon. Runs on every path a breath goes live by (created live, published
  # from a draft or schedule, released by moderation). Only for a named,
  # personal breath, and only when the member has no other breath.
  def welcome_first_breath
    return if post.first_breath? || post.anonymous? || post.page_id.present? || post.user_id.nil?
    return unless post.feed_visible?
    return if Post.where(user_id: post.user_id, status: :published).where.not(id: post.id).exists?

    post.update_column(:first_breath, true)
    FirstBreathWelcomeJob.perform_later(post.id)
  rescue StandardError => e
    Rails.logger.warn("[first-breath] post #{post.id}: #{e.class}: #{e.message}")
  end

  # The live "new breaths" pill on the public feed: a hidden marker in
  # #feed_incoming for anyone subscribed; a Stimulus controller counts the
  # markers and shows the pill.
  def announce_on_feed
    Turbo::StreamsChannel.broadcast_prepend_to(
      "feed:public",
      target: "feed_incoming",
      html: %(<div data-post-arrival="#{post.id}" hidden></div>).html_safe
    )
  rescue StandardError => e
    Rails.logger.warn "[feed-pill] broadcast failed for post #{post.id}: #{e.message}"
  end

  private

  attr_reader :post

  # A breath's video waits out of /reels until the breath itself goes out
  # (the New Year video stays a surprise until each member's midnight).
  def release_video_reel
    reel = post.reel
    reel.update_columns(moderation_status: Reel.moderation_statuses[:approved]) if reel&.moderation_pending_review?
  end
end
