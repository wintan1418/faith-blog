# frozen_string_literal: true

class Notification < ApplicationRecord
  # Enums
  enum :notification_type, {
    new_comment: 0,
    comment_reply: 1,
    new_follower: 2,
    post_featured: 3,
    new_post_in_room: 4,
    resource_approved: 5,
    resource_rejected: 6,
    mentioned: 7,
    post_liked: 8,
    comment_liked: 9,
    connection_request: 10,
    connection_accepted: 11,
    post_reshared: 12,
    direct_message: 13,
    breath_from_followee: 14,
    everyone_mention:     15,
    prayer_joined:        16,
    prayer_answered:      17,
    post_blocked:         18,
    post_held_for_review: 19,
    post_moderation_approved: 20,
    thread_new_voice:     21,
    badge_earned:         22,
    community_breath:          23, # were circle_* (Prayer Circles grew into Communities)
    community_prayer:          24,
    community_prayer_answered: 25,
    birthday:               26,
    content_removed:        27,
    skill_endorsed:         28,
    app_update:             29,
    rank_up:                30,
    series_new_part:        31,
    bible_reminder:         32,
    page_invite:            33,
    page_new_follower:      34,
    page_verified:          35,
    page_mentioned:         36,
    feedback_request:       37,
    contact_shared:         38,
    live_event:             39,
    community_joined:       40,
    we_missed_you:          41,
    friday_night_live:      42,
    first_breath:           43,
    status_reaction:        44,
    christmas_countdown:    45,
    page_claimed:           46,
    page_welcomed:          47,
    community_reply:        48, # a reply in a community thread you are part of
    community_mention:      49, # you were @mentioned in a community post or reply
    community_event:        50, # a new event on a community's calendar
    community_event_reminder: 51, # an event you said you would come to starts soon
    community_must_read:    52, # a leader marked a message as one not to miss
    community_pulse:        53, # the leader's weekly summary of their community
    community_join_request: 54, # someone asked to join from the public page
    community_join_accepted: 55, # your request to join was accepted
    people_near_you:        56, # someone in your city just joined, or the Sunday roundup
    profile_viewed:         57, # someone in your field, or hiring, viewed your profile
    profile_views_weekly:   58, # Monday: how many viewed your profile last week
    # 80s: Rooms (numbers kept apart from other work landing at the same time)
    room_champion:          80, # a Room's hosts picked you as a champion this month
    room_idea_opened:       81, # the Room you suggested is open
    quiz_duel_invite:       82, # one of your brethren wants a live Bible Quiz match
    fellowship_invite:      83, # one of your brethren wants to read a passage together (Fellowship)
    fellowship_prayed:      84, # your Fellowship partner prayed for you
    # 90s: 21 Days Together (January 2027)
    together_day:           90, # 6am Lagos: today's day of 21 Days Together
    together_nudge:         91  # 6pm Lagos: today's day is still open
  }

  # Associations
  belongs_to :user
  belongs_to :actor, class_name: "User", optional: true
  belongs_to :notifiable, polymorphic: true

  # Validations
  validates :notification_type, presence: true
  validate :not_between_blocked_members, on: :create

  # Alerts one member causes another (likes, comments, mentions, follows,
  # requests…). None of these are created between people where either has
  # blocked the other. Moderation and system alerts aren't affected.
  SOCIAL_TYPES = %w[
    new_comment comment_reply new_follower mentioned post_liked comment_liked connection_request
    connection_accepted post_reshared direct_message breath_from_followee everyone_mention prayer_joined
    prayer_answered thread_new_voice community_breath community_prayer community_prayer_answered birthday skill_endorsed
    series_new_part page_invite page_mentioned contact_shared community_joined first_breath status_reaction
    community_reply community_mention community_event community_event_reminder
    community_must_read community_join_request community_join_accepted profile_viewed
  ].freeze

  before_create :conceal_anonymous_author

  QUIET_HELD_PUSH = 1
  QUIET_HELD_EMAIL = 2
  scope :held_for_quiet_hours, -> { where("notifications.quiet_held > 0") }

  after_create_commit :deliver_email_notification
  after_create_commit :deliver_push_notification
  after_create_commit -> { user&.broadcast_unread_counts }

  # Scopes
  scope :unread, -> { where(read_at: nil) }
  scope :read, -> { where.not(read_at: nil) }
  scope :recent, -> { order(created_at: :desc) }
  scope :today, -> { where("created_at >= ?", Time.current.beginning_of_day) }
  # Everything except chat messages. Messages live in the Inbox (with its own badge),
  # like LinkedIn, so they don't bury comments, reactions and follows in Alerts.
  scope :activity, -> { where.not(notification_type: :direct_message) }

  # Instance methods
  # Reading an alert changes the badge on every page this member has open.
  def mark_as_read!
    return if read?

    update(read_at: Time.current)
    user&.broadcast_unread_counts
  end

  def read?
    read_at.present?
  end

  def unread?
    !read?
  end

  # The icon that marks each type on the web (the push and email text keep
  # their emoji; the site shows a real icon instead).
  WEB_ICONS = {
    new_comment: "comment", comment_reply: "reply", new_follower: "userplus",
    post_featured: "star", new_post_in_room: "users", resource_approved: "library",
    resource_rejected: "library", mentioned: "megaphone", post_liked: "heart",
    comment_liked: "heart", connection_request: "handshake", connection_accepted: "handshake",
    post_reshared: "repost", direct_message: "mail", breath_from_followee: "leaf",
    everyone_mention: "megaphone", prayer_joined: "pray", prayer_answered: "answered",
    post_blocked: "shield", post_held_for_review: "shield", post_moderation_approved: "checkcircle",
    thread_new_voice: "comment", badge_earned: "trophy", community_breath: "users",
    community_prayer: "pray", community_prayer_answered: "answered", birthday: "cake",
    content_removed: "shield", skill_endorsed: "thumbsup", app_update: "smartphone",
    rank_up: "sprout", series_new_part: "library", bible_reminder: "bookopen",
    page_invite: "building", page_new_follower: "userplus", page_verified: "badgecheck", page_mentioned: "megaphone",
    feedback_request: "chat", contact_shared: "mail", live_event: "megaphone",
    community_joined: "userplus", we_missed_you: "sparkles", friday_night_live: "trophy",
    first_breath: "sparkles", status_reaction: "heart", christmas_countdown: "gift", together_day: "handshake", together_nudge: "handshake",
    page_claimed: "badgecheck", page_welcomed: "sparkles",
    community_reply: "comment", community_mention: "megaphone",
    community_event: "calendar", community_event_reminder: "bell",
    community_must_read: "megaphone", community_pulse: "target",
    community_join_request: "userplus", community_join_accepted: "checkcircle",
    people_near_you: "mappin",
    profile_viewed: "views", profile_views_weekly: "views",
    room_champion: "star", room_idea_opened: "users",
    quiz_duel_invite: "trophy",
    fellowship_invite: "users", fellowship_prayed: "handshake"
  }.freeze

  def web_icon
    case notification_type.to_sym
    when :community_prayer then community_vocab[:icon]
    when :community_prayer_answered then community_vocab[:done_icon]
    else WEB_ICONS[notification_type.to_sym] || "bell"
    end
  end

  # Push and email text (keeps its emoji).
  def message = message_text(emoji: true)

  # The same words for the site, where the row's icon does the emoji's job.
  def web_message = message_text(emoji: false)

  def message_text(emoji:)
    e = ->(mark) { emoji ? mark : "" }
    case notification_type.to_sym
    when :new_comment
      "#{actor&.display_name || 'Someone'} commented on your post"
    when :comment_reply
      "#{actor&.display_name || 'Someone'} replied to your comment"
    when :new_follower
      "#{actor&.display_name || 'Someone'} started following you"
    when :post_featured
      "Your post has been featured!"
    when :new_post_in_room
      "New post in a room you follow"
    when :resource_approved
      "Your resource has been approved"
    when :resource_rejected
      "Your resource was not approved"
    when :mentioned
      "#{voice_name} mentioned you"
    when :post_liked
      "#{actor&.display_name || 'Someone'} reacted to your post"
    when :comment_liked
      "#{actor&.display_name || 'Someone'} reacted to your comment"
    when :connection_request
      "#{actor&.display_name || 'Someone'} wants to know you more"
    when :connection_accepted
      "#{actor&.display_name || 'Someone'} accepted your connection request"
    when :post_reshared
      "#{voice_name} reshared your post"
    when :direct_message
      direct_message_text
    when :breath_from_followee
      milestone = notifiable.respond_to?(:milestone_info) ? notifiable.milestone_info : nil
      if milestone
        "#{actor&.display_name || 'Someone'} #{milestone.about}. Say congratulations#{e.(" 🎉")}"
      else
        "#{actor&.display_name || 'Someone'} breathed"
      end
    when :everyone_mention
      "#{actor&.display_name || 'Someone'} mentioned everyone"
    when :thread_new_voice
      "#{actor&.display_name || 'Someone'} added their breath to a thread you're in#{e.(" 🧵")}"
    when :badge_earned
      badge = notifiable.respond_to?(:info) ? notifiable.info : nil
      badge ? "You earned the #{badge[:name]} badge#{e.(" #{badge[:emoji]}")}" : "You earned a new badge#{e.(" ✦")}"
    when :rank_up
      rank = notifiable.respond_to?(:rank) ? notifiable.rank : nil
      rank ? "You're now #{rank.a_name}#{e.(" #{rank.emoji}")}. Keep encouraging the brethren." : "You reached a new rank#{e.(" 🌱")}"
    when :prayer_joined
      "#{actor&.display_name || 'Someone'} joined your prayer chain"
    when :prayer_answered
      "A prayer you joined was just marked answered#{e.(" 🌟")}"
    when :post_blocked
      "Your post couldn't be published — it appears to violate our community guidelines."
    when :post_held_for_review
      "Your post is held for moderator review — we'll get back to you shortly."
    when :post_moderation_approved
      "Good news — your post passed moderation review and is now live."
    when :community_breath
      "#{actor&.display_name || 'Someone'} posted in #{community_name_suffix}"
    when :community_prayer
      v = community_vocab
      v[:notify_added, actor: actor&.display_name || "Someone", community: community_name_suffix] + e.(v[:notify_added_emoji])
    when :community_prayer_answered
      v = community_vocab
      v[:notify_done, actor: notifiable.try(:user)&.display_name || "Someone", community: community_name_suffix] + e.(v[:notify_done_emoji])
    when :community_joined
      "#{actor&.display_name || 'Someone'} joined #{community_name_suffix}#{e.(" 👋")}"
    when :community_reply
      "#{actor&.display_name || 'Someone'} replied in a thread in #{community_name_suffix}"
    when :community_mention
      "#{actor&.display_name || 'Someone'} mentioned you in #{community_name_suffix}"
    when :community_event
      "#{actor&.display_name || 'Someone'} added “#{notifiable.try(:title).to_s.truncate(50)}” to the calendar of #{community_name_suffix}"
    when :community_event_reminder
      "“#{notifiable.try(:title).to_s.truncate(50)}” in #{community_name_suffix} starts within the hour"
    when :community_must_read
      "#{actor&.display_name || 'A leader'} marked a message in #{community_name_suffix} as a must-read"
    when :community_pulse
      "Your weekly pulse for “#{notifiable.try(:name)}” is ready"
    when :community_join_request
      "#{actor&.display_name || 'Someone'} asked to join #{community_name_suffix}"
    when :community_join_accepted
      "You're in: “#{notifiable.try(:name)}” accepted your request"
    when :profile_viewed
      who = notifiable.try(:label) || "Someone"
      where = notifiable.try(:viewer_field).present? ? " in #{notifiable.viewer_field.downcase}" : ""
      who.start_with?("Someone") ? "#{who} viewed your profile" : "#{who}#{where} viewed your profile"
    when :profile_views_weekly
      notifiable.try(:message) || "People viewed your profile this week"
    when :room_champion
      "You're a champion in #{notifiable.try(:room)&.name || 'a Room'} this month#{e.(" ⭐")}. Thank you for showing up for people"
    when :room_idea_opened
      "The Room you suggested is open: #{notifiable.try(:name)}#{e.(" 🎉")}"
    when :fellowship_invite
      "#{actor&.display_name || 'Someone'} wants to read a passage with you in Fellowship. Tap to join"
    when :fellowship_prayed
      "#{actor&.display_name || 'Someone'} prayed for you after your Fellowship#{e.(" 🙏")}"
    when :quiz_duel_invite
      "#{actor&.display_name || 'Someone'} wants a live #{notifiable.try(:game_name) || 'Bible Quiz'} match. Tap to play"
    when :first_breath
      "#{actor&.display_name || 'Someone'} just posted for the first time. Say welcome#{e.(" 👋")}"
    when :status_reaction
      status_reaction_text(e)
    when :content_removed
      if notifiable.is_a?(Status)
        "#{e.("🛡 ")}Your status was removed because it appears to break our community guidelines."
      elsif notifiable.is_a?(Page)
        "#{e.("🛡 ")}A picture on your page “#{notifiable.name}” was removed because it breaks our community guidelines. Please choose another."
      elsif notifiable.is_a?(PortfolioItem)
        "#{e.("🛡 ")}“#{notifiable.title.to_s.truncate(40)}” was hidden from your portfolio because it breaks our community guidelines. Edit it or remove it."
      elsif notifiable.is_a?(Comment)
        "#{e.("🛡 ")}Your comment was hidden because it appears to break our community guidelines."
      else
        "#{e.("🛡 ")}Your profile photo was removed because it breaks our community guidelines. Please choose another."
      end
    when :skill_endorsed
      "#{actor&.display_name || 'Someone'} endorsed you for #{notifiable.try(:skill) || 'a skill'}#{e.(" 👍")}"
    when :we_missed_you
      notifiable.try(:message).presence || "We missed you on Brethreign#{e.(" 💚")}"
    when :people_near_you
      notifiable.try(:message).presence || "Someone near you joined Brethreign"
    when :friday_night_live
      notifiable.try(:alert_text, emoji: emoji, at: created_at).presence || "Friday Night Live is on Brethreign"
    when :christmas_countdown
      Christmas2026.alert_text_for(notifiable, emoji: emoji)
    when :together_day, :together_nudge
      Together.alert_text(notifiable, nudge: together_nudge?, emoji: emoji)
    when :live_event
      "#{e.("🔴 ")}#{notifiable.try(:title)} is live on Brethreign. Watch, check in and share the moments with brethren everywhere."
    when :app_update
      "#{e.("📲 ")}Brethreign #{notifiable.try(:latest_version)} is out. Update the app to get the newest features and fixes."
    when :series_new_part
      series = notifiable.try(:series)
      part = notifiable.try(:series_position)
      "#{actor&.display_name || 'Someone'} added #{part ? "Part #{part}" : 'a new part'} to “#{series&.title || 'a series you follow'}”#{e.(" 📖")}"
    when :bible_reminder
      reading = notifiable.try(:portion)&.label
      "Have you read your Bible today?#{" Today: #{reading}." if reading}#{e.(" 📖")}"
    when :page_invite
      "#{actor&.display_name || 'Someone'} invited you to help run #{page_name_for_alert} as #{notifiable.try(:role_label)&.downcase&.then { |r| r == 'admin' ? 'an admin' : "an #{r}" } || 'a member of its team'}"
    when :page_new_follower
      followers_alert_text
    when :page_verified
      "#{page_name_for_alert} is now verified#{e.(" ✓")}"
    when :page_claimed
      "#{actor&.display_name || 'Its leader'} claimed #{page_name_for_alert}#{e.(" 🎉")}"
    when :page_welcomed
      "Welcome to Brethreign! #{page_name_for_alert} is live and ready for your first post#{e.(" 🎉")}"
    when :page_mentioned
      "#{notifiable.try(:author_name) || 'Someone'} mentioned your page"
    when :feedback_request
      "#{e.("💬 ")}We'd love your feedback — #{notifiable.try(:duration_label) || '30 seconds'}#{": #{notifiable.title}" if notifiable.respond_to?(:title)}"
    when :contact_shared
      "#{actor&.display_name || 'Someone'} shared their contact details with you"
    when :birthday
      "#{e.("🎂 ")}It's #{actor&.display_name || 'a brother or sister'}'s birthday today. Wish them well!"
    else
      "You have a new notification"
    end
  end

  def target_path
    case notification_type.to_sym
    when :new_comment, :comment_reply
      Rails.application.routes.url_helpers.post_path(notifiable.post)
    when :new_follower
      # The follower may have deleted their account since (actor is then nil).
      if actor
        Rails.application.routes.url_helpers.user_path(actor.username)
      else
        Rails.application.routes.url_helpers.notifications_path
      end
    when :badge_earned, :rank_up
      Rails.application.routes.url_helpers.user_path(user.username)
    when :post_featured, :post_liked, :post_reshared, :mentioned, :breath_from_followee, :series_new_part, :everyone_mention, :prayer_joined, :prayer_answered, :post_blocked, :post_held_for_review, :post_moderation_approved, :comment_liked, :thread_new_voice, :first_breath
      post = underlying_post
      if post
        Rails.application.routes.url_helpers.post_path(post)
      else
        Rails.application.routes.url_helpers.notifications_path
      end
    when :new_post_in_room
      room = notifiable.respond_to?(:room) ? notifiable.room : notifiable
      Rails.application.routes.url_helpers.room_path(room)
    when :resource_approved, :resource_rejected
      Rails.application.routes.url_helpers.resources_item_path(notifiable)
    when :connection_request, :connection_accepted
      Rails.application.routes.url_helpers.my_connections_path
    when :direct_message
      Rails.application.routes.url_helpers.conversation_path(notifiable.conversation)
    when :community_breath
      # The channel the message is in, at the message.
      community = notifiable.try(:community)
      community ? Rails.application.routes.url_helpers.community_path(community, channel: notifiable.try(:channel)&.slug, anchor: "cw-post-#{notifiable.id}") : Rails.application.routes.url_helpers.communities_path
    when :community_prayer, :community_prayer_answered
      community = notifiable.try(:community)
      community ? Rails.application.routes.url_helpers.community_path(community, tab: "prayers") : Rails.application.routes.url_helpers.communities_path
    when :community_joined
      community = notifiable.try(:community)
      community ? Rails.application.routes.url_helpers.community_path(community, tab: "members") : Rails.application.routes.url_helpers.communities_path
    when :community_reply, :community_mention
      # Straight to the post the thread hangs from.
      community = notifiable.try(:community)
      post = notifiable.is_a?(CommunityReply) ? notifiable.breath : notifiable
      community ? Rails.application.routes.url_helpers.community_path(community, channel: post.channel&.slug, anchor: "cw-post-#{post.id}") : Rails.application.routes.url_helpers.communities_path
    when :community_must_read
      community = notifiable.try(:community)
      community ? Rails.application.routes.url_helpers.community_path(community, channel: notifiable.try(:channel)&.slug, anchor: "cw-post-#{notifiable.id}") : Rails.application.routes.url_helpers.communities_path
    when :community_pulse
      Rails.application.routes.url_helpers.community_path(notifiable, tab: "pulse")
    when :community_join_request
      community = notifiable.try(:community)
      community ? Rails.application.routes.url_helpers.community_path(community, tab: "members") : Rails.application.routes.url_helpers.communities_path
    when :community_join_accepted
      Rails.application.routes.url_helpers.community_path(notifiable)
    when :profile_viewed, :profile_views_weekly
      Rails.application.routes.url_helpers.profile_views_path
    when :room_champion
      room = notifiable.try(:room)
      room ? Rails.application.routes.url_helpers.room_path(room) : Rails.application.routes.url_helpers.rooms_path
    when :room_idea_opened
      room = notifiable.try(:room)
      room ? Rails.application.routes.url_helpers.room_path(room) : Rails.application.routes.url_helpers.rooms_path
    when :quiz_duel_invite
      Rails.application.routes.url_helpers.quiz_duel_path(notifiable)
    when :fellowship_invite, :fellowship_prayed
      Rails.application.routes.url_helpers.fellowship_game_path(notifiable)
    when :community_event, :community_event_reminder
      community = notifiable.try(:community)
      community ? Rails.application.routes.url_helpers.community_path(community, tab: "events") : Rails.application.routes.url_helpers.communities_path
    when :birthday
      Rails.application.routes.url_helpers.user_path(actor.username)
    when :contact_shared
      Rails.application.routes.url_helpers.brethren_card_path(actor.username)
    when :skill_endorsed
      Rails.application.routes.url_helpers.user_path(user.username, tab: "professional")
    when :bible_reminder
      chapter = notifiable.try(:portion)&.first
      routes = Rails.application.routes.url_helpers
      chapter ? routes.scripture_page_path(chapter.slug) : routes.feed_path
    when :page_invite
      Rails.application.routes.url_helpers.org_page_path(notifiable.page) # the invite banner is there
    when :page_new_follower, :page_verified, :page_claimed, :page_welcomed
      Rails.application.routes.url_helpers.org_page_path(notifiable)
    when :page_mentioned
      post = underlying_post
      post ? Rails.application.routes.url_helpers.post_path(post) : Rails.application.routes.url_helpers.notifications_path
    when :feedback_request
      Rails.application.routes.url_helpers.feedback_survey_path(notifiable)
    when :live_event
      Rails.application.routes.url_helpers.live_event_path(notifiable)
    when :we_missed_you
      notifiable.try(:path).presence || Rails.application.routes.url_helpers.feed_path
    when :people_near_you
      notifiable.try(:path).presence || Rails.application.routes.url_helpers.suggested_people_path
    when :status_reaction
      Rails.application.routes.url_helpers.status_viewer_path(user.username, status: notifiable_id)
    when :friday_night_live
      notifiable.try(:path).presence || Rails.application.routes.url_helpers.games_path
    when :christmas_countdown
      Rails.application.routes.url_helpers.christmas_path
    when :together_day, :together_nudge
      Rails.application.routes.url_helpers.together_path(anchor: "today")
    when :app_update
      Rails.application.routes.url_helpers.app_update_store_path # straight on to the Play Store
    when :content_removed
      if notifiable.is_a?(Status)
        Rails.application.routes.url_helpers.new_status_path
      elsif notifiable.is_a?(Page)
        Rails.application.routes.url_helpers.manage_org_page_path(notifiable)
      elsif notifiable.is_a?(PortfolioItem)
        Rails.application.routes.url_helpers.edit_settings_portfolio_item_path(notifiable)
      elsif notifiable.is_a?(Comment)
        notifiable.post ? Rails.application.routes.url_helpers.post_path(notifiable.post) : Rails.application.routes.url_helpers.notifications_path
      else
        Rails.application.routes.url_helpers.edit_settings_profile_path
      end
    else
      Rails.application.routes.url_helpers.notifications_path
    end
  rescue StandardError
    Rails.application.routes.url_helpers.notifications_path
  end

  # The Post this notification is "about", whatever record was stored as the
  # notifiable (Post, Comment, Like, Reshare…). Reaction notifications store
  # the Like, which has no #post — passing it straight to post_path built
  # /posts/<like-id>, a link to a breath that doesn't exist (or, on an id
  # collision, to somebody else's breath entirely).
  def underlying_post
    n = notifiable
    return n if n.is_a?(Post)
    return n.post if n.respond_to?(:post) && n.post.is_a?(Post)

    if n.respond_to?(:likeable)
      likeable = n.likeable
      return likeable if likeable.is_a?(Post)
      return likeable.post if likeable.respond_to?(:post) && likeable.post.is_a?(Post)
    end

    nil
  end

  # Who "said" it: a post written as a page speaks as the page, not as the
  # member who wrote it.
  def voice_name
    post = notifiable if notifiable.is_a?(Post)
    return post.page.name if post&.page && (actor_id.nil? || post.user_id == actor_id)

    actor&.display_name || "Someone"
  end

  # The page an alert is about (a Page, or a PageMembership's page).
  def page_name_for_alert
    page = notifiable.is_a?(Page) ? notifiable : notifiable.try(:page)
    page&.name.present? ? "“#{page.name}”" : "a page"
  end

  # "3 new people followed “Grace Chapel”": the one daily alert counts up
  # everyone who followed since it was made.
  def followers_alert_text
    page = notifiable
    return "Your page has a new follower" unless page.is_a?(Page)

    since = created_at || Time.current
    others = page.follows.where(created_at: (since - 1.second)..).where.not(user_id: actor_id).count
    name = actor&.display_name || "Someone"
    others.positive? ? "#{name} and #{others} #{others == 1 ? 'other' : 'others'} followed “#{page.name}”" : "#{name} followed “#{page.name}”"
  end

  # "“<community name>”" when the notifiable still has its community, else fallback.
  # The community's list wording (prayer for churches, support for the rest).
  def community_vocab
    Community::Vocabulary.for(notifiable.respond_to?(:community) ? notifiable.community&.kind : nil)
  end

  def community_name_suffix(fallback = "your community")
    name = notifiable.respond_to?(:community) ? notifiable.community&.name : nil
    name.present? ? "“#{name}”" : fallback
  end

  # Class methods
  def self.mark_all_as_read!(user)
    changed = user.notifications.unread.update_all(read_at: Time.current)
    # update_all skips callbacks, so tell the member's open pages ourselves.
    user.broadcast_unread_counts if changed.positive?
    changed
  end

  # The actor id to store for a notification about `post`: nil when the
  # actor is the hidden author of an anonymous breath, else unchanged.
  def self.anonymous_actor_id_for(post, actor_id)
    return actor_id unless post.is_a?(Post) && post.anonymous?

    actor_id == post.user_id ? nil : actor_id
  end

  private

  # Anonymous breaths must never unmask their author. Any notification about
  # an anonymous breath whose actor *is* that author (mentions, @everyone,
  # prayer answered, a quote, their own comment on it…) is stored with no
  # actor, so every copy — in-app, email, push — reads "Someone".
  # (Bulk insert_all paths call Notification.anonymous_actor_id_for directly.)
  def conceal_anonymous_author
    self.actor = nil if concealed_anonymous_author?
  end

  def concealed_anonymous_author?
    return false if actor_id.nil?

    post = underlying_post
    post.present? && post.anonymous? && post.user_id == actor_id
  rescue StandardError
    false
  end

  def deliver_email_notification
    return unless user.email_notifications_enabled?
    return if direct_message? && !user.email_messages_enabled? # chat emails switched off on their own
    return if page_welcomed? # the founder's inbox note that goes with it is emailed
    return if birthday? || skill_endorsed? || app_update? || rank_up? || bible_reminder? || page_new_follower? || page_mentioned? || feedback_request? || contact_shared? || live_event? || we_missed_you? || people_near_you? || profile_viewed? || profile_views_weekly? || friday_night_live? || first_breath? || status_reaction? || christmas_countdown? || together_day? || together_nudge? || community_pulse? || room_champion? || room_idea_opened? || quiz_duel_invite? || fellowship_invite? || fellowship_prayed? # a push and the alert are enough; no emails for these
    return if notifiable.is_a?(Message) && notifiable.quiet? # e.g. the welcome note, which has its own email
    return hold_for_quiet_hours(QUIET_HELD_EMAIL) if user.in_quiet_hours?

    NotificationMailer.with(notification: self).community_notification.deliver_later
  end

  # One chat notification per conversation: "Maria: See you at 7", or
  # "Maria sent you 3 messages" when several are waiting.
  # "Ada reacted 🙏 to your status", or "Ada and 3 others reacted to your status"
  # (one alert per status, refreshed as reactions come in; see StatusReaction).
  def status_reaction_text(e)
    name = actor&.display_name || "Someone"
    others = notifiable.try(:reactions_count).to_i - 1
    if others.positive?
      return "#{name} and #{others} #{others == 1 ? 'other' : 'others'} are praying for you#{e.(" 🙏")}" if notifiable.try(:prayer_request?)

      return "#{name} and #{others} #{others == 1 ? 'other' : 'others'} reacted to your status"
    end

    kind = notifiable.try(:status_reactions)&.find_by(user_id: actor_id)&.kind
    mark = Status::REACTIONS[kind]
    label = Status::REACTION_LABELS[kind]
    if label == "I prayed" then "#{name} prayed for you#{e.(" 🙏")}"
    elsif label then "#{name} is rooting for you#{e.(" 💪")}"
    else "#{name} reacted#{e.(" #{mark}") if mark} to your status"
    end
  end

  def direct_message_text
    name = actor&.display_name || "Someone"
    conversation = notifiable.try(:conversation)
    waiting = conversation ? conversation.unread_count_for(user) : 1
    return "#{name} sent you #{waiting} messages" if waiting > 1

    preview = notifiable.try(:body).to_s.squish
    return "#{name}: #{preview.truncate(120)}" if preview.present? && preview != "[deleted]"
    return "#{name} sent you a GIF" if notifiable.try(:has_gif?) && !notifiable.try(:deleted?)

    "#{name} sent you a message"
  end

  def deliver_push_notification
    web    = WebPushConfig.configured? && user.push_subscriptions.exists?
    native = NativePushConfig.configured? && user.push_devices.deliverable.exists?
    return unless web || native
    return if page_new_follower? # counted up in the alerts list; no buzz per follower
    return if feedback_request? && !notifiable.try(:also_push?) # surveys buzz only when the admin asked
    return hold_for_quiet_hours(QUIET_HELD_PUSH) if user.in_quiet_hours?

    PushNotificationJob.perform_later(self)
  end

  # During the member's quiet hours the buzz waits: QuietHoursSummaryJob sends
  # one summary when the window ends. (Bit flags, so one alert can wait for
  # both its push and its email.)
  def hold_for_quiet_hours(flag)
    update_column(:quiet_held, quiet_held | flag)
  end

  # Also called when a waiting chat notification is refreshed by a newer message.
  public :deliver_push_notification

  def not_between_blocked_members
    return if actor_id.blank? || user_id.blank? || actor_id == user_id
    return unless SOCIAL_TYPES.include?(notification_type.to_s)
    # The hidden author of an anonymous breath acts as "Someone" (see
    # conceal_anonymous_author). Holding their alert back because of a block
    # would tell the recipient who wrote it, so it goes like anyone's would.
    return if concealed_anonymous_author?

    errors.add(:base, "blocked") if MessageBlock.between?(user_id, actor_id)
  end
end
