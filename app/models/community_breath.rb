# frozen_string_literal: true

# A post inside a Community's private stream, the way a message works in a
# team chat: text with light formatting, @mentions of members, #channel
# links, up to four pictures, up to three files (documents or voice notes),
# an optional poll, emoji reactions and a thread of replies.
class CommunityBreath < ApplicationRecord
  include CommunityMentions

  MAX_IMAGES = 4
  MAX_IMAGE_SIZE = 10.megabytes
  IMAGE_TYPES = %w[image/jpeg image/png image/webp image/gif].freeze

  MAX_FILES = 3
  MAX_FILE_SIZE = 20.megabytes
  # video/webm is how a voice note recorded in the browser is identified
  # (WebM is one container for both); it is played as sound.
  AUDIO_TYPES = %w[audio/mpeg audio/mp4 audio/x-m4a audio/aac audio/ogg audio/wav audio/x-wav audio/webm video/webm].freeze
  # Documents people pass around a church or an office, and voice notes.
  FILE_TYPES = (%w[
    application/pdf text/plain text/csv
    application/msword application/vnd.openxmlformats-officedocument.wordprocessingml.document
    application/vnd.ms-excel application/vnd.openxmlformats-officedocument.spreadsheetml.sheet
    application/vnd.ms-powerpoint application/vnd.openxmlformats-officedocument.presentationml.presentation
  ] + AUDIO_TYPES).freeze
  FILE_ACCEPT = ".pdf,.doc,.docx,.xls,.xlsx,.ppt,.pptx,.txt,.csv,audio/*"

  belongs_to :community
  belongs_to :user
  belongs_to :channel, class_name: "CommunityChannel", optional: true
  has_many :replies, class_name: "CommunityReply", dependent: :destroy, inverse_of: :breath
  has_many :reactions, class_name: "CommunityReaction", as: :reactable, dependent: :destroy
  has_many :saves, class_name: "CommunitySave", dependent: :destroy
  has_many :acks, class_name: "CommunityAck", dependent: :destroy, inverse_of: :breath
  has_one :poll, class_name: "CommunityPoll", dependent: :destroy, inverse_of: :breath
  has_many_attached :images
  has_many_attached :files

  # A post may be pictures or files alone, but never empty. A poll needs its question.
  validates :body, length: { maximum: 2_000 }
  validates :body, presence: true, unless: -> { images.attached? || files.attached? }
  validates :body, presence: { message: "is the poll's question, so it can't be blank" }, if: -> { poll.present? }
  validate :images_are_acceptable
  validate :files_are_acceptable
  validate :poll_is_acceptable

  scope :recent, -> { order(created_at: :desc) }
  # Pinned posts first (newest pin on top), then the rest, newest first.
  scope :stream_order, -> { order(Arel.sql("pinned_at DESC NULLS LAST, community_breaths.created_at DESC")) }
  scope :matching, ->(words) {
    like = "%#{sanitize_sql_like(words.to_s.strip)}%"
    where("community_breaths.body ILIKE :q OR community_breaths.id IN (SELECT community_breath_id FROM community_replies WHERE body ILIKE :q)", q: like)
  }

  scope :must_read, -> { where.not(must_read_at: nil) }

  def pinned? = pinned_at.present?
  def must_read? = must_read_at.present?
  def imported? = imported_name.present?

  # Where a brought-across message came from, for its "from …" label.
  def imported_source = imported_from == "slack" ? "Slack" : "WhatsApp"
  def seen_by?(user) = user_id == user&.id || acks.any? { |a| a.user_id == user&.id }

  # A leader marks a message as one nobody should miss: it stays at the top
  # for each person until they tap Seen, and everyone who is not muted is
  # told once.
  def must_read!(by:)
    return if must_read?

    update_columns(must_read_at: Time.current)
    community.audience(channel: channel, level: :mentions, except: [ by.id, user_id ]).find_each do |member|
      Notification.create!(user: member, actor: by, notifiable: self, notification_type: :community_must_read)
    rescue StandardError => e
      Rails.logger.error("[CommunityBreath] must-read notify failed for user #{member.id}: #{e.class}: #{e.message}")
    end
  end

  # Members who can see this message and have not tapped Seen.
  def not_seen_by
    people = community.community_memberships
    people = people.where(user_id: channel.channel_members.select(:user_id)).or(people.where(role: %i[owner admin])) if channel&.private?
    User.where(id: people.select(:user_id)).where.not(id: [ user_id, *acks.map(&:user_id) ])
  end

  def edited? = edited_at.present?
  def mention_channel = channel
  def saved_by?(user) = saves.any? { |s| s.user_id == user&.id }

  after_create_commit :notify_community, unless: :welcome?
  after_create_commit -> { community.announce_change(id, "post") }
  after_update_commit -> { community.announce_change(id, "edit") }
  after_update_commit :notify_new_mentions
  after_destroy_commit -> { community.announce_change(id, "remove") }

  private

  def images_are_acceptable
    return unless images.attached?

    errors.add(:images, "can be at most #{MAX_IMAGES} pictures") if images.size > MAX_IMAGES
    images.each do |image|
      errors.add(:images, "must be JPEG, PNG, WebP or GIF pictures") unless IMAGE_TYPES.include?(image.content_type)
      errors.add(:images, "must each be under 10 MB") if image.byte_size > MAX_IMAGE_SIZE
    end
  end

  def files_are_acceptable
    return unless files.attached?

    errors.add(:files, "can be at most #{MAX_FILES} files") if files.size > MAX_FILES
    files.each do |file|
      errors.add(:files, "must be a PDF, Word, Excel, PowerPoint, text or audio file") unless FILE_TYPES.include?(file.content_type)
      errors.add(:files, "must each be under 20 MB") if file.byte_size > MAX_FILE_SIZE
    end
  end

  def poll_is_acceptable
    errors.add(:base, poll.errors.full_messages.to_sentence) if poll&.new_record? && !poll.valid?
  end

  # Communities are groups of people who know each other: direct fanout, to
  # the people who can see the channel and want every post. Someone
  # mentioned by name gets the mention alert instead of the general one.
  def notify_community
    mentioned = mentioned_members.pluck(:id)
    notify_mentions
    community.audience(channel: channel, level: :everything, except: [ user_id, *mentioned ]).find_each do |member|
      Notification.create!(user: member, actor: user, notifiable: self, notification_type: :community_breath)
    rescue StandardError => e
      Rails.logger.error("[CommunityBreath] notify failed for user #{member.id}: #{e.class}: #{e.message}")
    end
  end
end
