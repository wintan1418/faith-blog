# frozen_string_literal: true

class Announcement < ApplicationRecord
  belongs_to :user, optional: true

  # Short recordings of the real feature, shown big on a "What's new" slide.
  # The Nth demo goes on the Nth slide marked [[demo]] (or [[demo:N]] picks
  # one by number); the Nth poster is the still shown before demo N plays.
  has_many_attached :demos
  has_many_attached :demo_posters

  DEMO_TYPES = %w[video/mp4 video/webm image/gif image/png image/jpeg image/webp].freeze
  DEMO_MAX = 25.megabytes

  enum :kind, { release: 0, new_member: 1, custom: 2 }, prefix: :kind

  validates :title, presence: true, length: { maximum: 160 }
  validates :kicker, length: { maximum: 80 }, allow_blank: true
  validate :demos_are_short_clips

  before_validation :default_published_at, on: :create

  scope :active, -> {
    where("published_at IS NULL OR published_at <= ?", Time.current)
      .where("expires_at IS NULL OR expires_at >= ?", Time.current)
  }

  scope :releases,    -> { kind_release }
  scope :new_members, -> { kind_new_member }

  # Most recent active release announcement, used by the feed banner.
  def self.latest_release
    releases.active.order(published_at: :desc).first
  end

  # "What's new" slides: each line of a release's body is one feature.
  #   "🎂 Birthdays — Celebrate your brethren on their day"
  # (emoji optional; " — ", " - " or ": " separates the title from the description).
  # A line may end with markers in double brackets:
  #   [[background_rain]]  a control or button on its slide (the action)
  #   [[demo]] / [[demo:2]] a recorded demo of the feature (see `demos`)
  #   [[computers]]        computers only (the phone apps and phones skip it)
  # A slide can have both an action and a demo: "... [[fellowship]] [[demo]]".
  Slide = Struct.new(:emoji, :title, :text, :action, :demo, :computers, keyword_init: true) do
    def demo? = demo.present?
    def computers_only? = computers.present?
  end
  # One recording on a slide: the file, its poster and whether it plays as a video.
  Demo = Struct.new(:file, :poster, keyword_init: true) do
    def video? = file.content_type.to_s.start_with?("video/")

    # A computer recording (wider than tall) gets a screen frame, not a phone.
    def landscape?
      [ file, poster ].compact.any? do |blob|
        width, height = blob.metadata.values_at("width", "height").map(&:to_i)
        width.positive? && height.positive? && width > height
      end
    end
  end

  MARKERS = /\s*\[\[([a-z_]+)(?::(\d+))?\]\]\s*\z/
  EMOJI_START = /\A(\p{Extended_Pictographic}(?:\uFE0F|\u200D\p{Extended_Pictographic})*)\s*/

  def slides
    next_demo = 0
    body.to_s.lines.map { |l| l.strip.sub(/\A[-*•]\s+/, "") }.compact_blank.map do |line|
      emoji = line[EMOJI_START, 1]
      line = line.sub(EMOJI_START, "") if emoji
      markers = []
      while (marker = line.match(MARKERS))
        markers.unshift([ marker[1], marker[2] ])
        line = line.sub(MARKERS, "")
      end
      demo = markers.find { |name, _| name == "demo" }
      demo &&= demo[1] ? demo[1].to_i : (next_demo += 1)
      action = markers.map(&:first).find { |name| !%w[demo computers].include?(name) }
      title, text = line.split(/\s+[—–-]\s+|:\s+/, 2)
      Slide.new(emoji: emoji || "✨", title: title.to_s.strip, text: text.to_s.strip.presence, action: action,
                demo: demo, computers: markers.any? { |name, _| name == "computers" })
    end
  end

  # The recording for a slide marked [[demo]], if one is attached for it.
  def demo_for(slide)
    return unless slide.demo?

    file = ordered(demos)[slide.demo - 1]
    return unless file

    Demo.new(file: file.blob, poster: ordered(demo_posters)[slide.demo - 1]&.blob)
  end

  # The release this person hasn't seen yet (none for brand-new members: they get the full app anyway).
  def self.unseen_release_for(user)
    return unless user

    release = latest_release
    return unless release && release.slides.any?
    return if user.seen_release_id.to_i >= release.id
    return if (release.published_at || release.created_at) < user.created_at

    release
  end

  # New-member events from the last 7 days, used in the feed timeline.
  def self.recent_new_members(limit: 8)
    new_members.active.includes(:user).order(published_at: :desc).limit(limit)
  end

  private

  # Attachments in the order they were added (the order an admin picked them).
  def ordered(attachments)
    attachments.attachments.sort_by(&:id)
  end

  def demos_are_short_clips
    demos.each do |demo|
      next unless demo.blob

      errors.add(:demos, "must be an mp4, webm, gif or picture") unless DEMO_TYPES.include?(demo.blob.content_type)
      errors.add(:demos, "must each be under 25 MB") if demo.blob.byte_size > DEMO_MAX
    end
    demo_posters.each do |poster|
      next unless poster.blob

      errors.add(:demo_posters, "must be pictures") unless poster.blob.content_type.to_s.start_with?("image/")
    end
  end

  def default_published_at
    self.published_at ||= Time.current
  end
end
