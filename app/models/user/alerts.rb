# frozen_string_literal: true

# Notifications, mentions and push: what tells a member something happened,
# and the unread badges.
module User::Alerts
  extend ActiveSupport::Concern

  included do
    has_many :notifications, dependent: :destroy
    # Notifications this user triggered for others: keep them, show "Someone".
    has_many :acted_notifications, class_name: "Notification", foreign_key: :actor_id, dependent: :nullify
    has_many :mentions, dependent: :delete_all
    has_many :push_subscriptions, dependent: :destroy
    # Phones running the iOS / Android apps
    has_many :push_devices, class_name: "ApplicationPushDevice", as: :owner, dependent: :destroy
  end

  # Alerts badge: activity only (messages are counted on the Inbox).
  def unread_notifications_count
    # Memoized: the navbar, layout and app markers ask several times per page.
    @unread_notifications_count ||= notifications.activity.unread.count
  end

  # Push fresh unread counts to this member's open pages (navbar badges and the
  # count the apps read for their tab badges), so they change without a refresh.
  def broadcast_unread_counts
    fresh = User.find(id) # the counts above are memoized per instance
    Turbo::StreamsChannel.broadcast_replace_to(
      [ self, :badges ], target: "unread_counts", partial: "shared/unread_counts",
      locals: { messages: fresh.unread_conversations_count, notifications: fresh.unread_notifications_count }
    )
  rescue StandardError => e
    Rails.logger.warn("[User##{id}] unread count broadcast failed: #{e.class}: #{e.message}")
  end
end
