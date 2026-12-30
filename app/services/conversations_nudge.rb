# frozen_string_literal: true

# Once a week the founder sends members who have gone quiet a short inbox
# message with three conversations people are enjoying (ConversationsThisWeek),
# so they have somewhere easy to jump back in. It pushes like any message but
# sends no email (the weekly digest carries the same conversations for them).
#
# "Gone quiet" (gone_quiet): a member for at least QUIET_AFTER_JOINING, who in the last
# QUIET_WINDOW replied to nobody and posted at most once. Never more than one
# of these in NUDGE_GAP, and none for anyone who switched them off
# (Settings, Notifications).
#
#   ConversationsNudge.preview(user)   # the words one person would get
#   ConversationsNudge.deliver!        # => number sent
module ConversationsNudge
  FOUNDER = "wintan"
  HOUSE = PeopleToFollow::HOUSE
  OPT_OUT_KEY = "no-weekly-conversations"
  QUIET_WINDOW = 14.days
  QUIET_AFTER_JOINING = 3.days
  NUDGE_GAP = 6.days
  SETTINGS_URL = "https://brethreign.com/settings/notifications"

  module_function

  def founder = User.find_by(username: FOUNDER)

  # Everyone who has gone quiet (the weekly digest asks this too).
  def gone_quiet(now = Time.current)
    since = now - QUIET_WINDOW
    talkers = Comment.where(created_at: since..).select(:user_id)
    posters = Post.where(published_at: since..).group(:user_id).having("COUNT(*) > 1").select(:user_id)
    User.active
        .where(created_at: ..(now - QUIET_AFTER_JOINING))
        .where.not(username: [ FOUNDER, *HOUSE ])
        .where.not(id: talkers).where.not(id: posters)
  end

  def gone_quiet?(user, now = Time.current) = gone_quiet(now).exists?(id: user.id)

  # Who gets this week's message: gone quiet, not messaged in NUDGE_GAP, not switched off.
  def quiet_members(now = Time.current)
    gone_quiet(now)
      .where("users.conversations_nudged_at IS NULL OR users.conversations_nudged_at < ?", now - NUDGE_GAP)
      .where.not("? = ANY (users.dismissed_cards)", OPT_OUT_KEY)
  end

  def preview(user, posts = ConversationsThisWeek.for(user))
    return nil if posts.empty?

    name = user.display_name.to_s.split.first.presence || user.username
    lines = posts.map do |post|
      people = post.comments_count
      "💬 #{topic(post)} by @#{post.user.username} (#{people} #{people == 1 ? 'reply' : 'replies'})\n#{link(post)}"
    end
    <<~TEXT.strip
      Hi #{name} 👋

      A few conversations people are enjoying on Brethreign this week. Have a look and add your voice, they'd love to hear from you:

      #{lines.join("\n\n")}

      Keep breathing.
      Wintan
      Founder, Brethreign

      (One of these a week at most. To switch them off: #{SETTINGS_URL})
    TEXT
  end

  def topic(post)
    text = post.title.presence || post.content&.to_plain_text.to_s.squish
    text = text.truncate(70, separator: " ")
    "\"#{text}\""
  end

  def link(post) = Rails.application.routes.url_helpers.post_url(post, host: "brethreign.com", protocol: "https")

  def deliver!(users: quiet_members, now: Time.current)
    from = founder or return 0

    users.where.not(id: from.id).find_each.count do |user|
      body = preview(user)
      next false if body.nil?

      conversation = Conversation.find_or_create_between!(from, user)
      conversation.messages.create!(sender: from, body: body, quiet: true)
      user.update_column(:conversations_nudged_at, now)
    rescue StandardError => e
      Rails.logger.warn("[conversations nudge] user #{user.id} failed: #{e.class}: #{e.message}")
      false
    end
  end
end
