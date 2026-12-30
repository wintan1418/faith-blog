# frozen_string_literal: true

class WeeklyDigestMailer < ApplicationMailer
  WINDOW = 7.days

  # Sends a Sunday-morning digest to one user. Skipped when the user has
  # turned off email notifications (the job already filters, this is the
  # belt-and-braces guard for direct invocation).
  def weekly_digest
    @user = params.fetch(:user)
    return if @user.email_notifications_enabled == false

    @range = WINDOW.ago.beginning_of_day..Time.current
    @host  = default_url_host
    # Members who have gone quiet get the week's liveliest conversations
    # instead, so there is somewhere easy to jump back in.
    @conversations  = ConversationsNudge.gone_quiet?(@user) ? ConversationsThisWeek.for(@user) : []
    @top_breaths    = @conversations.presence || top_breaths_for(@user)
    @top_breaths_heading = @conversations.any? ? "Conversations worth joining this week" : "What your circle has been breathing"
    @user_breaths   = @user.posts.where(status: :published, published_at: @range).count
    @open_prayers   = open_prayers_for(@user)
    @streak         = @user.current_breath_streak.to_i
    @longest_streak = @user.longest_breath_streak.to_i
    @new_followers      = new_followers_for(@user)
    @badges             = @user.user_badges.where(awarded_at: @range).order(:awarded_at)
    @answered_in_circle = answered_in_circle_for(@user)
    @chain_joiners      = chain_joiners_count_for(@user)
    @unsubscribe_url = build_unsubscribe_url(@user)
    @feed_url        = Rails.application.routes.url_helpers.feed_url(host: default_url_host)

    mail to: @user.email,
         subject: @conversations.any? ? conversations_subject(@conversations.size) : weekly_subject(@top_breaths.size, @user_breaths)
  end

  private

  def top_breaths_for(user)
    following_ids = user.following.pluck(:id)

    # Followers have a circle to draw from; brand new accounts get the
    # featured / community-wide best so the email isn't empty.
    base =
      if following_ids.any?
        Post.where(user_id: following_ids)
      else
        Post.where(featured: true)
      end

    digest_visible(base, viewer: user)
        .where(published_at: @range)
        .where(anonymous: [ false, nil ])
        .order(Arel.sql("(likes_count * 2 + comments_count * 3 + views_count * 0.1) DESC"))
        .limit(5)
        .includes(:user, :room)
  end

  # Brethren who started following the user this week.
  def new_followers_for(user)
    Follow.where(following: user, created_at: @range)
          .order(created_at: :desc)
          .includes(:follower)
          .limit(6)
  end

  # Answered prayers this week from the user's circle (people they follow,
  # plus their own) — the celebration section.
  def answered_in_circle_for(user)
    circle_ids = user.following.pluck(:id) + [ user.id ]
    digest_visible(Post.where(user_id: circle_ids, prayer_answered_at: @range), viewer: user)
        .where(anonymous: false)
        .order(prayer_answered_at: :desc)
        .limit(3)
        .includes(:user)
  end

  # How many brethren joined the user's OWN prayer chains this week.
  def chain_joiners_count_for(user)
    PrayerIntercession.joins(:post)
                      .where(posts: { user_id: user.id }, created_at: @range)
                      .count
  end

  def open_prayers_for(user)
    digest_visible(user.prayed_for_posts, viewer: user)
        .where(prayer_status: Post.prayer_statuses[:prayer_pending])
        .order(updated_at: :desc)
        .limit(3)
        .includes(:user)
  end

  # Posts an email may show: the same bar as the public feed (live AND
  # moderation-approved, no suspended pages), never from a private room,
  # never by a suspended member, and never by a member whose profile is
  # private (other than the recipient's own breaths). An email can be
  # forwarded, so nothing in it may be more visible than the public site.
  def digest_visible(scope, viewer:)
    hidden_authors = Profile.where(public_profile: false).where.not(user_id: viewer.id).select(:user_id)
    scope.merge(Post.published)
         .where("posts.room_id IS NULL OR posts.room_id IN (?)", Room.public_rooms.select(:id))
         .where(user_id: User.where(active: true).select(:id))
         .where.not(user_id: hidden_authors)
  end

  def weekly_subject(breaths_seen, user_breaths)
    if user_breaths.zero? && breaths_seen.zero?
      "Brethreign — your circle is quiet, come back in"
    elsif user_breaths.zero?
      "Your week at Brethreign — #{breaths_seen} breaths from your circle"
    else
      "Your week at Brethreign — you breathed #{user_breaths} time#{user_breaths == 1 ? "" : "s"}"
    end
  end

  def conversations_subject(count)
    "#{count == 1 ? 'A conversation' : "#{count} conversations"} worth joining on Brethreign this week"
  end

  def build_unsubscribe_url(user)
    token = Rails.application.message_verifier(:weekly_digest_unsubscribe).generate(user.id, expires_in: 30.days)
    Rails.application.routes.url_helpers.email_unsubscribes_weekly_digest_url(token: token, host: default_url_host)
  end

  def default_url_host
    Rails.application.config.action_mailer.default_url_options&.dig(:host) || "brethreign.com"
  end
end
