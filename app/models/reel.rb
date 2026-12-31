# frozen_string_literal: true

# A reel: a short vertical video (up to two minutes) shown full screen in /reels.
# The uploaded file is converted on our server (ReelProcessingJob) into a sharp
# 720p MP4 and a light 480p one, with a cover picture. The original is then
# deleted, and the location and camera details in it never reach anyone.
# Reels are in preview: only admins can post them for now (Reel.can_post?).
class Reel < ApplicationRecord
  # Two minutes while only admins post (the podcast announcement runs 1:54).
  # Think again about length when Reels open to everyone.
  MAX_SECONDS = 120
  # Preview: at most this many reels on the site at once (removing one frees a
  # space; failed uploads don't count). Raise it when Reels open up.
  CAP = 6
  MAX_BYTES = 200.megabytes
  CAPTION_MAX = 300
  VIDEO_TYPES = %w[video/mp4 video/quicktime video/webm video/x-m4v video/3gpp].freeze

  enum :state, { processing: 0, ready: 1, failed: 2 }, prefix: :state, validate: true
  enum :moderation_status, { approved: 0, pending_review: 1, blocked: 2 }, prefix: :moderation

  belongs_to :user
  has_many :reel_likes, dependent: :delete_all
  has_many :reel_saves, class_name: "ReelSave", dependent: :delete_all
  has_many :comments, class_name: "ReelComment", dependent: :delete_all
  has_one_attached :source
  has_one_attached :video
  has_one_attached :video_small
  has_one_attached :poster

  validates :caption, length: { maximum: CAPTION_MAX }
  validate :source_is_a_video, on: :create
  validate :within_cap, on: :create

  before_validation :normalize_caption
  after_create_commit :process_video

  scope :published, lambda {
    state_ready.moderation_approved.where(removed_at: nil).joins(:user).where(users: { active: true })
  }

  # Preview: only admins post; everyone else (the team included) watches.
  def self.can_post?(user) = user.present? && (user.admin? || user.super_admin?)

  def self.counted_toward_cap = where(removed_at: nil).where.not(state: :failed)
  def self.spaces_left = [ CAP - counted_toward_cap.count, 0 ].max
  def self.full? = spaces_left.zero?

  def published? = state_ready? && moderation_approved? && removed_at.nil?
  def seconds = (duration_ms.to_i / 1000.0).round
  def liked_by?(user) = user.present? && reel_likes.exists?(user_id: user.id)
  def owned_by?(user) = user.present? && user.id == user_id
  def body = caption # what the moderation queue shows

  # Taken down by its author, a moderator or the AI check. The files go with it.
  def remove!
    update_columns(removed_at: Time.current, updated_at: Time.current)
    [ source, video, video_small, poster ].each { |file| file.purge_later if file.attached? }
  end

  private

  def normalize_caption
    self.caption = caption.to_s.gsub(/\r\n?/, "\n").strip.presence
  end

  def within_cap
    errors.add(:base, "Reels are capped at #{CAP} for now. Remove one to post another.") if Reel.full?
  end

  def source_is_a_video
    return errors.add(:source, "is missing. Choose a video.") unless source.attached?

    blob = source.blob
    errors.add(:source, "must be an MP4, MOV or WebM video.") unless VIDEO_TYPES.include?(blob.content_type)
    errors.add(:source, "must be smaller than #{MAX_BYTES / 1.megabyte} MB.") if blob.byte_size > MAX_BYTES
  end

  def process_video
    ReelProcessingJob.perform_later(self)
  end
end
