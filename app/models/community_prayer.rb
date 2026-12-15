# frozen_string_literal: true

# An entry on a Community's shared prayer list. Members tap "Prayed"
# (CommunityPrayerAmen) to say they carried it; the one who asked, or the
# community owner, marks it answered.
class CommunityPrayer < ApplicationRecord
  belongs_to :community
  belongs_to :user

  has_many :amens, class_name: "CommunityPrayerAmen", dependent: :destroy

  enum :status, { open: 0, answered: 1 }, prefix: :prayer

  validates :title, presence: true, length: { maximum: 160 }
  validates :details, length: { maximum: 1_000 }, allow_blank: true

  scope :recent, -> { order(created_at: :desc) }

  after_create_commit :notify_community_of_request

  def prayed_by?(user)
    return false unless user

    amens.exists?(user_id: user.id)
  end

  def mark_answered!(by:)
    update!(status: :answered, answered_at: Time.current)
    community.audience(level: :everything, except: by.id).find_each do |member|
      Notification.create!(user: member, actor: by, notifiable: self, notification_type: :community_prayer_answered)
    rescue StandardError => e
      Rails.logger.error("[CommunityPrayer] answered notify failed for user #{member.id}: #{e.class}: #{e.message}")
    end
  end

  private

  def notify_community_of_request
    community.audience(level: :everything, except: user_id).find_each do |member|
      Notification.create!(user: member, actor: user, notifiable: self, notification_type: :community_prayer)
    rescue StandardError => e
      Rails.logger.error("[CommunityPrayer] notify failed for user #{member.id}: #{e.class}: #{e.message}")
    end
  end
end
