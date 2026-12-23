# frozen_string_literal: true

# "We missed you": once a day (5pm UTC · 6pm Lagos · 5pm London) members who
# haven't been on Brethreign for 5 to 60 days get one warm nudge (an alert, a
# push and a short email) that shows what they actually missed: replies and
# reactions on their breaths, new followers, connection requests, unread
# messages, new people from their country, the newest toon.
#
# At most one nudge per member a week, and none after three in a row that
# brought them back no sooner. Members who turned it off (Settings →
# Notifications) get none.
module WinBack
  AWAY_MIN = 5.days
  AWAY_MAX = 60.days
  EVERY = 7.days
  MAX_UNANSWERED = 3
  OPT_OUT_KEY = "no-we-missed-you"
  # The first run: the founder sees the plan before anything goes out.
  FIRST_DAY = Date.new(2026, 12, 9)

  module_function

  def today = Time.current.utc.to_date

  # When a member was last on Brethreign.
  def last_active_at(user) = [ user.last_seen_at, user.current_sign_in_at ].compact.max

  def eligible_scope(now = Time.current)
    LandingNumbers.members_scope
      .where(active: true)
      .where.not(role: User.roles.slice("admin", "super_admin").values)
      .where("GREATEST(COALESCE(users.last_seen_at, 'epoch'), COALESCE(users.current_sign_in_at, 'epoch')) BETWEEN ? AND ?",
             now - AWAY_MAX, now - AWAY_MIN)
      .where.not("? = ANY(users.dismissed_cards)", OPT_OUT_KEY)
  end

  def eligible?(user, now = Time.current)
    return false if user.card_dismissed?(OPT_OUT_KEY)
    return false unless eligible_scope(now).exists?(id: user.id)
    return false if WinBackNudge.where(user: user, created_at: (now - EVERY)..).exists?

    unanswered = WinBackNudge.where(user: user).where("created_at > ?", last_active_at(user) || Time.at(0)).count
    unanswered < MAX_UNANSWERED
  end

  # Runs the day's nudges. Safe to run twice: one nudge per member per day.
  def run!(now = Time.current)
    day = now.utc.to_date
    return 0 if day < FIRST_DAY

    sent = 0
    eligible_scope(now).find_each do |user|
      next unless eligible?(user, now)

      sent += 1 if nudge!(user, now)
    rescue StandardError => e
      Rails.logger.warn("[win back] #{user.id}: #{e.class}: #{e.message}")
    end
    Rails.logger.info("[win back] #{day}: #{sent} nudged")
    sent
  end

  def nudge!(user, now = Time.current)
    nudge = WinBackNudge.create!(user: user, sent_on: now.utc.to_date, items: items_for(user, now))
    Notification.create!(user: user, notifiable: nudge, notification_type: :we_missed_you)
    if user.email_notifications_enabled? && user.email.present? && user.confirmed_at.present?
      WinBackMailer.with(nudge: nudge).we_missed_you.deliver_later
    end
    nudge
  rescue ActiveRecord::RecordNotUnique
    nil # already nudged today
  end

  # Up to three real things they missed, most personal first.
  def items_for(user, now = Time.current)
    since = last_active_at(user) || (now - AWAY_MIN)
    items = []

    replies = Comment.joins(:post).where(posts: { user_id: user.id }).where.not(user_id: user.id).where(created_at: since..).count
    items << { text: "#{replies} #{replies == 1 ? 'reply' : 'replies'} on your breaths while you were away", path: "/notifications" } if replies.positive?

    reactions = Like.where(likeable_type: "Post", likeable_id: user.posts.select(:id)).where.not(user_id: user.id).where(created_at: since..).count
    items << { text: "#{reactions} #{reactions == 1 ? 'reaction' : 'reactions'} on your breaths", path: "/notifications" } if reactions.positive?

    followers = Follow.where(following_id: user.id, created_at: since..).count
    items << { text: "#{followers} new #{followers == 1 ? 'follower' : 'followers'}", path: "/notifications" } if followers.positive?

    requests = ConnectionRequest.pending.where(receiver_id: user.id, created_at: since..).count
    items << { text: "#{requests} #{requests == 1 ? 'person wants' : 'people want'} to connect with you", path: "/my-connections" } if requests.positive?

    if (viewed = ProfileViews.highlight_for(user, since))
      items << viewed.symbolize_keys.except(:icon)
    end

    unread = user.unread_conversations_count.to_i
    items << { text: "#{unread} unread #{unread == 1 ? 'conversation' : 'conversations'} in your inbox", path: "/inbox" } if unread.positive?

    if (country = country_of(user))
      fresh = Ahoy::Visit.where(country: country, user_id: LandingNumbers.members_scope.where(created_at: since..).where.not(id: user.id).select(:id))
                         .distinct.count(:user_id)
      if fresh.positive?
        items << { text: "#{fresh} new #{fresh == 1 ? 'member' : 'members'} from #{country_name(country)} joined", path: "/people" }
      end
    end

    if (toon = latest_toon(since))
      items << { text: "New toon: #{toon.title.presence || 'a new episode'}", path: "/posts/#{toon.to_param}" }
    end

    if items.empty? && (best = best_breath_this_week(now))
      items << { text: "This week's most-loved breath: “#{best.title.presence || best.content.to_plain_text.truncate(60)}”", path: "/posts/#{best.to_param}" }
    end

    items.first(3).map(&:stringify_keys)
  end

  def country_of(user)
    Ahoy::Visit.where(user_id: user.id).where.not(country: [ nil, "", "??" ]).order(started_at: :desc).pick(:country)
  end

  def country_name(code)
    City.where(country_code: code.to_s.upcase).pick(:country_name).presence || code
  rescue StandardError
    code
  end

  def latest_toon(since)
    room = Room.find_by(slug: "toons")
    return unless room

    Post.where(room: room, status: :published, moderation_status: 0).where(published_at: since..).order(published_at: :desc).first
  end

  def best_breath_this_week(now)
    Post.where(status: :published, moderation_status: 0, anonymous: [ false, nil ], published_at: (now - 7.days)..)
        .order(Arel.sql("(likes_count * 2 + comments_count * 3) DESC")).first
  end
end
