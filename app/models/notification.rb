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
    work_anniversary:       59, # the 1st: a connection's (or your own) work anniversary this month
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
    community_must_read community_join_request community_join_accepted profile_viewed work_anniversary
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

  # What the alert says, where it links and its icon live with its type, in
  # app/models/notification/kinds/ (see Notification::Kind).
  def kind = Notification::Kind.for(self)

  # The icon that marks the type on the web (the push and email text keep
  # their emoji; the site shows a real icon instead).
  def web_icon = kind.icon

  # Push and email text (keeps its emoji).
  def message = message_text(emoji: true)

  # The same words for the site, where the row's icon does the emoji's job.
  def web_message = message_text(emoji: false)

  def message_text(emoji:) = kind.text(emoji: emoji)

  def target_path
    kind.path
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

  # "“<community name>”" when the notifiable still has its community, else fallback.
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
    return if birthday? || work_anniversary? || skill_endorsed? || app_update? || rank_up? || bible_reminder? || page_new_follower? || page_mentioned? || feedback_request? || contact_shared? || live_event? || we_missed_you? || people_near_you? || profile_viewed? || profile_views_weekly? || friday_night_live? || first_breath? || status_reaction? || christmas_countdown? || together_day? || together_nudge? || community_pulse? || room_champion? || room_idea_opened? || quiz_duel_invite? || fellowship_invite? || fellowship_prayed? # a push and the alert are enough; no emails for these
    return if notifiable.is_a?(Message) && notifiable.quiet? # e.g. the welcome note, which has its own email
    return hold_for_quiet_hours(QUIET_HELD_EMAIL) if user.in_quiet_hours?

    NotificationMailer.with(notification: self).community_notification.deliver_later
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
