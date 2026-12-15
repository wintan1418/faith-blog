# frozen_string_literal: true

# A post inside a Community's private stream, the way a message works in a
# team chat: text with light formatting, @mentions of members, #channel
# links, up to four pictures, emoji reactions and a thread of replies.
class CommunityBreath < ApplicationRecord
  include CommunityMentions

  MAX_IMAGES = 4
  MAX_IMAGE_SIZE = 10.megabytes
  IMAGE_TYPES = %w[image/jpeg image/png image/webp image/gif].freeze

  belongs_to :community
  belongs_to :user
  belongs_to :channel, class_name: "CommunityChannel", optional: true
  has_many :replies, class_name: "CommunityReply", dependent: :destroy, inverse_of: :breath
  has_many :reactions, class_name: "CommunityReaction", as: :reactable, dependent: :destroy
  has_many_attached :images

  # A post may be pictures alone, but never empty.
  validates :body, length: { maximum: 2_000 }
  validates :body, presence: true, unless: -> { images.attached? }
  validate :images_are_acceptable

  scope :recent, -> { order(created_at: :desc) }
  # Pinned posts first (newest pin on top), then the rest, newest first.
  scope :stream_order, -> { order(Arel.sql("pinned_at DESC NULLS LAST, created_at DESC")) }

  def pinned? = pinned_at.present?

  after_create_commit :notify_community, unless: :welcome?

  private

  def images_are_acceptable
    return unless images.attached?

    errors.add(:images, "can be at most #{MAX_IMAGES} pictures") if images.size > MAX_IMAGES
    images.each do |image|
      errors.add(:images, "must be JPEG, PNG, WebP or GIF pictures") unless IMAGE_TYPES.include?(image.content_type)
      errors.add(:images, "must each be under 10 MB") if image.byte_size > MAX_IMAGE_SIZE
    end
  end

  # Communities are groups of people who know each other: direct fanout.
  # Someone mentioned by name gets the mention alert instead of the general one.
  def notify_community
    mentioned = mentioned_members.pluck(:id)
    notify_mentions
    community.members.where.not(id: [ user_id, *mentioned ]).find_each do |member|
      Notification.create!(user: member, actor: user, notifiable: self, notification_type: :community_breath)
    rescue StandardError => e
      Rails.logger.error("[CommunityBreath] notify failed for user #{member.id}: #{e.class}: #{e.message}")
    end
  end
end
