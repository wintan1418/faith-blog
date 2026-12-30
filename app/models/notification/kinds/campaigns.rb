# frozen_string_literal: true

# Alerts Brethreign sends everyone (or one member) on its own: app updates,
# Bible reminders, surveys, live events, win-backs and seasonal campaigns.
class Notification::Kinds::Campaigns < Notification::Kind
  # Straight on to the Play Store.
  kind :app_update, icon: "smartphone", path: -> { routes.app_update_store_path } do
    "#{e("📲 ")}Brethreign #{notifiable.try(:latest_version)} is out. Update the app to get the newest features and fixes."
  end

  kind :bible_reminder, icon: "bookopen", path: :todays_chapter do
    reading = notifiable.try(:portion)&.label
    "Have you read your Bible today?#{" Today: #{reading}." if reading}#{e(" 📖")}"
  end

  kind :feedback_request, icon: "chat", path: -> { routes.feedback_survey_path(notifiable) } do
    "#{e("💬 ")}We'd love your feedback — #{notifiable.try(:duration_label) || '30 seconds'}#{": #{notifiable.title}" if notifiable.respond_to?(:title)}"
  end

  kind :live_event, icon: "megaphone", path: -> { routes.live_event_path(notifiable) } do
    "#{e("🔴 ")}#{notifiable.try(:title)} is live on Brethreign. Watch, check in and share the moments with brethren everywhere."
  end

  kind :we_missed_you, icon: "sparkles", path: -> { notifiable.try(:path).presence || routes.feed_path } do
    notifiable.try(:message, emoji: emoji).presence || "We missed you on Brethreign#{e(" 💚")}"
  end

  kind :christmas_countdown, icon: "gift", path: -> { routes.christmas_path } do
    Christmas2026.alert_text_for(notifiable, emoji: emoji)
  end

  kind :together_day, icon: "handshake", path: :together do
    Together.alert_text(notifiable, nudge: false, emoji: emoji)
  end

  kind :together_nudge, icon: "handshake", path: :together do
    Together.alert_text(notifiable, nudge: true, emoji: emoji)
  end

  private

  def todays_chapter
    chapter = notifiable.try(:portion)&.first
    chapter ? routes.scripture_page_path(chapter.slug) : routes.feed_path
  end

  def together = routes.together_path(anchor: "today")
end
