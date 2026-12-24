# frozen_string_literal: true

# The morning summary after quiet hours: one push ("3 messages while you
# slept, from Marcus, Ada and Tolu") and, if any held alert would have been
# emailed, one email. Alerts already read in the app are left out.
class QuietHoursSummary
  PUSH_TAG = "brethreign-quiet-summary"
  NAMES_SHOWN = 3

  def initialize(user)
    @user = user
  end

  # Sends the summary for everything held, then releases it. Returns the text
  # sent, or nil when there was nothing left to say.
  def deliver!
    held = @user.notifications.held_for_quiet_hours.includes(:actor, :notifiable).to_a
    return if held.empty?

    # Release first so an overlapping run can't send the same summary twice.
    released = Notification.where(id: held.map(&:id)).held_for_quiet_hours.update_all(quiet_held: 0)
    return if released.zero?

    unread = held.select { |n| n.read_at.nil? }
    return if unread.empty?

    @text = text_for(unread)
    @path = path_for(unread)
    push! if held.any? { |n| n.quiet_held.anybits?(Notification::QUIET_HELD_PUSH) }
    email!(unread) if @user.email_notifications_enabled? && held.any? { |n| n.quiet_held.anybits?(Notification::QUIET_HELD_EMAIL) }
    @text
  end

  # "3 messages while you slept, from Marcus, Ada and Tolu", plus ", and 2
  # other alerts"; or "While you slept: Ada prayed for you, and 3 more".
  def text_for(unread)
    chats, others = unread.partition(&:direct_message?)
    return others_text(others) if chats.empty?

    count = chats.sum { |n| n.notifiable.try(:conversation)&.unread_count_for(@user).to_i.nonzero? || 1 }
    text = "#{count} #{count == 1 ? 'message' : 'messages'} while you slept, from #{names(chats)}"
    text += ", and #{others.size} other #{others.size == 1 ? 'alert' : 'alerts'}" if others.any?
    text
  end

  private

  def others_text(others)
    first = others.max_by(&:created_at).message_text(emoji: false)
    return "While you slept: #{first}" if others.one?

    "While you slept: #{first}, and #{others.size - 1} more"
  end

  def names(chats)
    people = chats.filter_map { |n| n.actor&.display_name }.uniq
    people = [ "someone" ] if people.empty?
    shown = people.first(NAMES_SHOWN)
    shown << "#{people.size - NAMES_SHOWN} others" if people.size > NAMES_SHOWN
    shown.to_sentence(last_word_connector: " and ", two_words_connector: " and ")
  end

  def path_for(unread)
    helpers = Rails.application.routes.url_helpers
    return helpers.notifications_path unless unread.all?(&:direct_message?)

    conversations = unread.filter_map { |n| n.notifiable.try(:conversation_id) }.uniq
    conversations.one? ? helpers.conversation_path(conversations.first) : helpers.conversations_path
  end

  def push!
    if WebPushConfig.configured?
      @user.push_subscriptions.find_each do |sub|
        sub.deliver(title: "Brethreign", body: @text, url: @path, icon: "/icon.png", tag: PUSH_TAG)
      end
    end

    devices = @user.push_devices.deliverable.to_a
    return if devices.empty? || !NativePushConfig.configured?

    ApplicationPushNotification.new(
      title: "Brethreign", body: @text, sound: "default", thread_id: PUSH_TAG,
      badge: @user.unread_notifications_count + @user.unread_conversations_count,
      google_data: { android: { notification: { tag: PUSH_TAG } } },
      apple_data: { "apns-collapse-id": PUSH_TAG },
      data: { path: @path, tag: PUSH_TAG }
    ).deliver_later_to(devices)
  rescue StandardError => e
    Rails.logger.error("[quiet hours] push for user #{@user.id} failed: #{e.class}: #{e.message}")
  end

  def email!(unread)
    NotificationMailer.with(user: @user, summary: @text, path: @path,
                            lines: unread.sort_by(&:created_at).last(8).map { |n| n.message_text(emoji: true) })
                      .quiet_hours_summary.deliver_later
  end
end
