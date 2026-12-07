# frozen_string_literal: true

# A post inside a Community's private stream. Plain text: the community is a
# room of people who know each other, not a stage.
class CommunityBreath < ApplicationRecord
  belongs_to :community
  belongs_to :user

  validates :body, presence: true, length: { maximum: 2_000 }

  scope :recent, -> { order(created_at: :desc) }

  after_create_commit :notify_community

  private

  # Communities are groups of people who know each other: direct fanout.
  def notify_community
    community.members.where.not(id: user_id).find_each do |member|
      Notification.create!(user: member, actor: user, notifiable: self, notification_type: :community_breath)
    rescue StandardError => e
      Rails.logger.error("[CommunityBreath] notify failed for user #{member.id}: #{e.class}: #{e.message}")
    end
  end
end
