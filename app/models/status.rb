# frozen_string_literal: true

# A status: a text card or a photo that lasts 24 hours, shown to the audience
# the author picks (followers, connections, close friends or one community).
# Pictures are re-encoded on upload (StatusImage): resized, metadata stripped.
class Status < ApplicationRecord
  include AttachmentValidatable

  LIFETIME = 24.hours
  PURGE_AFTER = 7.days # expired statuses (and their photos) are deleted this long after expiring
  DAILY_LIMIT = 30
  TEXT_MAX = 700    # the same as WhatsApp
  CAPTION_MAX = 700
  IMAGE_MAX_BYTES = 4.megabytes

  # Backgrounds for text statuses: [css background, text colour].
  BACKGROUNDS = {
    "evergreen" => [ "linear-gradient(160deg,#0f4a36 0%,#07120d 100%)", "#f5f1e6" ],
    "mint"      => [ "linear-gradient(160deg,#3cdb9d 0%,#0d8a5f 100%)", "#05140e" ],
    "gold"      => [ "linear-gradient(160deg,#f3d58a 0%,#c99a2e 100%)", "#2a1d04" ],
    "sunrise"   => [ "linear-gradient(170deg,#ffb36b 0%,#e5484d 55%,#7b3fb8 100%)", "#fff8f0" ],
    "night"     => [ "linear-gradient(165deg,#1b2a6b 0%,#0a0f2c 100%)", "#eef1ff" ],
    "ocean"     => [ "linear-gradient(160deg,#2f8fd3 0%,#123a7a 100%)", "#f2f8ff" ],
    "rose"      => [ "linear-gradient(160deg,#f7a6c1 0%,#b3125e 100%)", "#fff5f9" ],
    "plum"      => [ "linear-gradient(160deg,#9b6ad8 0%,#3d1a6e 100%)", "#f7f1ff" ],
    "light"     => [ "#f5f1e6", "#14201b" ],
    "dark"      => [ "#0b1110", "#eef4f1" ]
  }.freeze
  FONTS = %w[sans serif bold].freeze
  CARDS = %w[verse grateful win pray open_to_work hiring christmas].freeze # christmas: the /christmas day card

  REACTIONS = {
    "heart" => "❤️", "joy" => "😂", "wow" => "😮", "fire" => "🔥",
    "prayed" => "🙏", "rooting" => "💪"
  }.freeze
  REACTION_LABELS = { "prayed" => "I prayed", "rooting" => "Rooting for you" }.freeze
  # The label a ready-made card wears in the viewer, so people know how to respond.
  CARD_LABELS = {
    "verse" => "📖 Verse of today", "grateful" => "🌤 Grateful", "win" => "🏆 Win of the week",
    "pray" => "🙏 Prayer request", "open_to_work" => "💼 Open to work", "hiring" => "📣 Hiring"
  }.freeze

  enum :kind, { text: 0, photo: 1, shared: 2 }, prefix: :kind, validate: true
  enum :audience, { followers: 0, connections: 1, close_friends: 2, community: 3 }, prefix: :for, validate: true
  enum :moderation_status, { approved: 0, pending_review: 1, blocked: 2 }, prefix: :moderation

  belongs_to :user
  belongs_to :community, optional: true
  belongs_to :shareable, polymorphic: true, optional: true
  belongs_to :removed_by, class_name: "User", optional: true
  belongs_to :reshared_from, class_name: "User", optional: true # whose status this reshares
  belongs_to :reshare_of, class_name: "Status", optional: true # the status this reshare copies
  has_many :reshares, class_name: "Status", foreign_key: :reshare_of_id, inverse_of: :reshare_of, dependent: :nullify
  has_one_attached :image
  has_many :status_views, dependent: :delete_all
  has_many :status_reactions, dependent: :delete_all
  has_many :reports, as: :reportable, dependent: :destroy
  has_many :notifications, as: :notifiable, dependent: :delete_all

  before_validation :set_expiry, on: :create
  before_validation :normalize_text

  validates :background, inclusion: { in: BACKGROUNDS.keys }, if: :kind_text?
  validates :font, inclusion: { in: FONTS }, allow_nil: true
  validates :card, inclusion: { in: CARDS }, allow_nil: true
  validates :body, presence: true, length: { maximum: TEXT_MAX }, if: :kind_text?
  validates :body, length: { maximum: CAPTION_MAX }, if: -> { kind_photo? || kind_shared? }
  validates :shareable, presence: true, if: :kind_shared?
  validate :photo_attached, if: :kind_photo?
  validate :image_type_and_size
  validate :community_membership, if: :for_community?
  validate :daily_limit, on: :create
  validate :language_is_clean, if: :will_save_change_to_body?
  validates :soundtrack_key, inclusion: { in: ->(_) { StatusTrack.keys } }, allow_nil: true
  validates :soundtrack_start, numericality: { only_integer: true, greater_than_or_equal_to: 0, less_than: 120 }, allow_nil: true
  validate :song_url_allowed
  validates :song_youtube_id, format: { with: SongLink::YOUTUBE_ID }, allow_nil: true

  after_create_commit :moderate

  scope :live, -> { where(removed_at: nil).where("statuses.expires_at > ?", Time.current) }
  scope :expired_for_purge, -> { where("statuses.expires_at < ?", PURGE_AFTER.ago) }

  AUDIENCE_SQL = <<~SQL.squish.freeze
    (statuses.audience = :followers AND (
       EXISTS (SELECT 1 FROM follows f WHERE f.follower_id = :viewer AND f.following_id = statuses.user_id)
       OR EXISTS (SELECT 1 FROM connection_requests cr WHERE cr.status = :accepted AND
         ((cr.sender_id = :viewer AND cr.receiver_id = statuses.user_id) OR (cr.receiver_id = :viewer AND cr.sender_id = statuses.user_id)))))
    OR (statuses.audience = :connections AND
       EXISTS (SELECT 1 FROM connection_requests cr WHERE cr.status = :accepted AND
         ((cr.sender_id = :viewer AND cr.receiver_id = statuses.user_id) OR (cr.receiver_id = :viewer AND cr.sender_id = statuses.user_id))))
    OR (statuses.audience = :close_friends AND
       EXISTS (SELECT 1 FROM close_friendships cf WHERE cf.user_id = statuses.user_id AND cf.friend_id = :viewer))
    OR (statuses.audience = :community AND
       EXISTS (SELECT 1 FROM community_memberships cm WHERE cm.community_id = statuses.community_id AND cm.user_id = :viewer))
  SQL

  # Every live status this member may see: their own (unless removed), and
  # others' that are approved, by someone active and not blocked either way,
  # whose audience includes them. All values go in as bind parameters.
  def self.visible_to(viewer)
    return none unless viewer

    binds = audiences.symbolize_keys.merge(viewer: viewer.id, accepted: ConnectionRequest.statuses[:accepted])
    others = live.moderation_approved.joins(:user).where(users: { active: true })
                 .where.not(user_id: [ viewer.id, *viewer.blocked_user_ids ])
                 .where(AUDIENCE_SQL, binds)
    live.where(user_id: viewer.id).or(live.where(id: others.select(:id)))
  end

  def visible_to?(viewer)
    viewer.present? && Status.visible_to(viewer).exists?(id)
  end

  def live?
    removed_at.nil? && expires_at > Time.current
  end

  def mine?(viewer) = viewer.present? && viewer.id == user_id

  def background_css = BACKGROUNDS.fetch(background.presence || "evergreen").first
  def text_color = BACKGROUNDS.fetch(background.presence || "evergreen").last

  def audience_label
    case audience
    when "followers" then "Followers"
    when "connections" then "Connections"
    when "close_friends" then "Close friends"
    when "community" then community&.name || "Community"
    end
  end

  # Counts by reaction, e.g. { "heart" => 3, "prayed" => 2 }.
  def reaction_counts
    status_reactions.group(:kind).count
  end

  # Taken down by a moderator or the AI check (the author is told).
  def remove!(by: nil, notify: true)
    return if removed_at

    update_columns(removed_at: Time.current, removed_by_id: by&.id, moderation_status: Status.moderation_statuses[:blocked])
    Notification.create(user: user, notifiable: self, notification_type: :content_removed) if notify
  end

  # Can `viewer` put this on their own status? Only statuses shared with all
  # followers (never a close-friends, connections or community one, which
  # would leak past the circle it was meant for), from people who allow it.
  def reshare_refusal(viewer)
    return "That status isn't available any more." unless live? && visible_to?(viewer)
    return "You can't reshare your own status." if mine?(viewer)
    return "Only statuses shared with followers can be reshared." unless for_followers?
    return "#{user.display_name} doesn't allow reshares." unless user.status_reshares_allowed?
    return "#{reshared_from.display_name} doesn't allow reshares." if reshared_from && !reshared_from.status_reshares_allowed?
    return "That breath can't be reshared." if kind_shared? && !(shareable && StatusShare.shareable?(viewer, shareable))

    nil
  end

  def reshareable_by?(viewer) = reshare_refusal(viewer).nil?

  # The quote a status reply carries into the chat, kept even after the
  # status expires (the photo itself goes; its tiny blurred preview stays).
  def quote_snapshot
    { "kind" => kind, "text" => body.to_s.squish.truncate(140), "bg" => background.presence || "evergreen",
      "placeholder" => placeholder, "author_id" => user_id }
  end

  def prayer_request? = card == "pray"

  # The first Bible reference in the words ("Psalm 46:10"), for a "Read the
  # chapter" chip in the viewer. Text and captions only.
  def scripture_reference
    return nil if body.blank? || kind_shared?

    Scripture::Reference.scan(body).first&.first
  rescue StandardError
    nil
  end

  def self.reaction_label(kind) = REACTION_LABELS[kind] || REACTIONS[kind]

  def soundtrack = (StatusTrack.find(soundtrack_key) if soundtrack_key.present?)

  def song_service = (SongLink.service_for(song_url) if song_url.present?)

  SONG_CLIP_SECONDS = 30

  # A YouTube song plays in the viewer through YouTube's own player, from
  # song_start (the author's pick, or ?t= in the link) for about 30 seconds.
  def attach_youtube(url = song_url)
    self.song_youtube_id = SongLink.youtube_id(url)
    picked = song_start.to_i.positive? ? song_start.to_i : (SongLink.start_from(url) || 0)
    self.song_start = song_youtube_id ? picked.clamp(0, SongLink::MAX_START) : nil
  end

  # Fill in the song's title and artist (Spotify/Apple/YouTube/Audiomack).
  def look_up_song!
    return if song_url.blank?

    info = SongLink.lookup(song_url)
    self.song_url = info.url
    self.song_title = info.title
    self.song_artist = info.artist
    attach_youtube(info.url)
  rescue SongLink::Invalid
    errors.add(:song_url, "must be a Spotify, Apple Music, YouTube or Audiomack link")
  end

  private

  def set_expiry
    self.expires_at ||= Time.current + LIFETIME
  end

  def normalize_text
    self.body = body.to_s.strip.gsub(/\r\n?/, "\n").gsub(/\n{3,}/, "\n\n").presence
    self.background = nil unless kind_text?
    self.font = nil unless kind_text?
    self.shareable = nil unless kind_shared?
    self.community_id = nil unless for_community?
    self.soundtrack_key = soundtrack_key.presence
    self.soundtrack_start = soundtrack_key ? soundtrack_start.to_i.clamp(0, 119) : nil
    self.song_url = song_url.to_s.strip.presence
    if song_url.nil?
      self.song_youtube_id = nil
      self.song_start = nil
    end
  end

  def song_url_allowed
    return if song_url.blank?

    SongLink.normalize(song_url)
  rescue SongLink::Invalid
    errors.add(:song_url, "must be a Spotify, Apple Music, YouTube or Audiomack link")
  end

  def photo_attached
    errors.add(:image, "is needed for a photo status") unless image.attached?
  end

  def image_type_and_size
    validate_image_attachment(:image, max_bytes: IMAGE_MAX_BYTES) if image.attached?
  end

  def community_membership
    if community.nil? || !CommunityMembership.exists?(community_id: community_id, user_id: user_id)
      errors.add(:community, "must be one you belong to")
    end
  end

  def daily_limit
    return if user.nil? || user.moderation_exempt?
    return if Status.where(user_id: user_id).where(created_at: 24.hours.ago..).count < DAILY_LIMIT

    errors.add(:base, "You've shared #{DAILY_LIMIT} statuses today. Try again tomorrow.")
  end

  def language_is_clean
    return if user&.moderation_exempt?

    errors.add(:base, CleanLanguage::MESSAGE) if CleanLanguage.offensive?(body)
  end

  def moderate
    if user&.moderation_exempt? || (body.blank? && !image.attached?)
      update_columns(moderated_at: Time.current)
    elsif Ai::Moderation::Client.stub?
      StatusModerationJob.perform_now(self)
    else
      StatusModerationJob.perform_later(self)
    end
  rescue StandardError => e
    Rails.logger.warn("[Status##{id}] moderation enqueue failed: #{e.class}: #{e.message}")
  end
end
