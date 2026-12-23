# frozen_string_literal: true

# Bringing members back, with what they actually missed (an alert, a push and
# a short email): replies and reactions on their breaths, messages,
# connection requests, new followers, people they follow breathing, a live
# event about to start, new people from their country, the newest toon.
#
# Two tiers, one ladder:
#   catch_up  a day to four days away. Only if something real and personal
#             happened, or nothing goes out.
#   missed    five to sixty days away ("We missed you"). Falls back to the
#             week's most-loved breath when nothing personal happened.
# Nudges since they were last on: the first after a day away, the second
# after three days, the third after a week, then nothing until they return
# (three ignored). Never more than one a day.
#
# It runs every hour and sends in each member's own time zone at the hour
# they usually use Brethreign, kept between 8am and 9pm (never at night).
# Members who turned it off (Settings, Notifications) get none.
module WinBack
  AWAY_MIN = 24.hours
  CATCH_UP_UNTIL = 5.days
  AWAY_MAX = 60.days
  # How long they've been away before the 1st, 2nd and 3rd nudge.
  LADDER = [ 1.day, 3.days, 7.days ].freeze
  MAX_UNANSWERED = LADDER.size
  MIN_GAP = 20.hours
  SEND_HOURS = (8..21)
  DEFAULT_HOUR = 18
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
    return false if WinBackNudge.where(user: user, created_at: (now - MIN_GAP)..).exists?

    unanswered = WinBackNudge.where(user: user).where("created_at > ?", last_active_at(user) || Time.at(0)).count
    return false if unanswered >= MAX_UNANSWERED

    away(user, now) >= LADDER[unanswered]
  end

  def away(user, now = Time.current) = now - (last_active_at(user) || Time.at(0))

  def tier_for(user, now = Time.current) = away(user, now) < CATCH_UP_UNTIL ? "catch_up" : "missed"

  # The hour (in their own zone) they're usually on: the hour they were last
  # active, kept to waking hours.
  def send_hour(user, zone)
    last = last_active_at(user)
    return DEFAULT_HOUR unless last

    last.in_time_zone(zone).hour.clamp(SEND_HOURS.min, SEND_HOURS.max)
  end

  def due_now?(user, now = Time.current)
    zone = MemberTimeZone.for(user)
    local = now.in_time_zone(zone)
    SEND_HOURS.cover?(local.hour) && local.hour == send_hour(user, zone)
  end

  # Runs this hour's nudges. Safe to run twice: one nudge per member per day.
  # hourly: false sends to everyone eligible now (tests, the admin preview).
  def run!(now = Time.current, hourly: true)
    day = now.utc.to_date
    return 0 if day < FIRST_DAY

    sent = 0
    eligible_scope(now).includes(profile: :city).find_each do |user|
      next if hourly && !due_now?(user, now)
      next unless eligible?(user, now)

      sent += 1 if nudge!(user, now)
    rescue StandardError => e
      Rails.logger.warn("[win back] #{user.id}: #{e.class}: #{e.message}")
    end
    Rails.logger.info("[win back] #{now.utc.strftime('%F %H:00')}: #{sent} nudged")
    sent
  end

  def nudge!(user, now = Time.current)
    tier = tier_for(user, now)
    items = items_for(user, now, personal_only: tier == "catch_up")
    return nil if tier == "catch_up" && items.empty? # nothing real: stay quiet

    nudge = WinBackNudge.create!(user: user, sent_on: now.utc.to_date, tier: tier, items: items)
    Notification.create!(user: user, notifiable: nudge, notification_type: :we_missed_you)
    if user.email_notifications_enabled? && user.email.present? && user.confirmed_at.present?
      WinBackMailer.with(nudge: nudge).we_missed_you.deliver_later
    end
    nudge
  rescue ActiveRecord::RecordNotUnique
    nil # already nudged today
  end

  # Up to three real things they missed, most personal first: replies and
  # messages, then people, then events. personal_only leaves out the general
  # fallbacks (new members, toons, the week's best breath).
  def items_for(user, now = Time.current, since: nil, personal_only: false)
    since ||= last_active_at(user) || (now - AWAY_MIN)
    items = []

    replies = Comment.joins(:post).where(posts: { user_id: user.id }).where.not(user_id: user.id).where(created_at: since..).count
    items << { text: "#{replies} #{replies == 1 ? 'reply' : 'replies'} on your breaths", path: "/notifications", icon: "message" } if replies.positive?

    if (viewed = ProfileViews.highlight_for(user, since))
      items << viewed.symbolize_keys.except(:icon)
    end

    unread = user.unread_conversations_count.to_i
    items << { text: "#{unread} unread #{unread == 1 ? 'conversation' : 'conversations'} in your inbox", path: "/inbox", icon: "inbox" } if unread.positive?

    requests = ConnectionRequest.pending.where(receiver_id: user.id, created_at: since..).count
    items << { text: "#{requests} #{requests == 1 ? 'person wants' : 'people want'} to connect with you", path: "/my-connections", icon: "userplus" } if requests.positive?

    followers = Follow.where(following_id: user.id, created_at: since..).count
    items << { text: "#{followers} new #{followers == 1 ? 'follower' : 'followers'}", path: "/notifications", icon: "users" } if followers.positive?

    reactions = Like.where(likeable_type: "Post", likeable_id: user.posts.select(:id)).where.not(user_id: user.id).where(created_at: since..).count
    items << { text: "#{reactions} #{reactions == 1 ? 'reaction' : 'reactions'} on your breaths", path: "/notifications", icon: "heart" } if reactions.positive?

    if (line = followed_breathed(user, since))
      items << { text: line, path: "/feed/following", icon: "sparkles" }
    end

    if (live = LiveEvent.where(starts_at: now..(now + 6.hours)).order(:starts_at).first)
      hours = ((live.starts_at - now) / 3600.0).round
      soon = hours < 1 ? "starts within the hour" : "starts in about #{hours} #{hours == 1 ? 'hour' : 'hours'}"
      items << { text: "#{live.title} #{soon}", path: "/live/#{live.to_param}", icon: "trophy" }
    end

    unless personal_only
      if (country = country_of(user))
        fresh = Ahoy::Visit.where(country: country, user_id: LandingNumbers.members_scope.where(created_at: since..).where.not(id: user.id).select(:id))
                           .distinct.count(:user_id)
        if fresh.positive?
          items << { text: "#{fresh} new #{fresh == 1 ? 'member' : 'members'} from #{country_name(country)} joined", path: "/people", icon: "users" }
        end
      end

      if (toon = latest_toon(since))
        items << { text: "New toon: #{toon.title.presence || 'a new episode'}", path: "/posts/#{toon.to_param}", icon: "sparkles" }
      end

      if items.empty? && (best = best_breath_this_week(now))
        items << { text: "This week's most-loved breath: “#{best.title.presence || best.content.to_plain_text.truncate(60)}”", path: "/posts/#{best.to_param}", icon: "heart" }
      end
    end

    items.first(3).map(&:stringify_keys)
  end

  # "Grace and 4 others you follow breathed": public, signed breaths only
  # (anonymous breaths never name anyone).
  def followed_breathed(user, since)
    ids = Post.where(user_id: Follow.where(follower_id: user.id).select(:following_id))
              .where(status: :published, moderation_status: 0, anonymous: [ false, nil ], published_at: since..)
              .where.not(user_id: user.blocked_user_ids)
              .order(published_at: :desc).pluck(:user_id).uniq
    return if ids.empty?

    first = User.find_by(id: ids.first)
    name = first&.display_name.presence || first&.username || "Someone"
    others = ids.size - 1
    others.zero? ? "#{name}, who you follow, breathed" : "#{name} and #{others} #{others == 1 ? 'other' : 'others'} you follow breathed"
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
