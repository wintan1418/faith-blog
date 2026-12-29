# frozen_string_literal: true

# Friday Night Live: every Friday 7–8pm UTC (8pm Lagos · 7pm London) the
# whole community plays one thing together. One row per Friday holds the
# activity, whether it's skipped, and what has gone out (see FridayNightLive).
class FridayNight < ApplicationRecord
  ACTIVITIES = {
    "word_hunt" => { name: "Word Hunt race", path: "/games/word-hunt", pitch: "Find the most words in the live Word Hunt in one hour." },
    "quiz"      => { name: "Bible Quiz night", path: "/games/quiz", pitch: "Play the Bible Quiz. Best total score in the hour wins." },
    "toon"      => { name: "Toon premiere", path: "/rooms/toons", pitch: "A new Brethreign Toon drops. Read it together and talk about it." },
    "fellowship" => { name: "Fellowship night", path: "/fellowship", pitch: "Read a passage with someone new and see what they saw." }
  }.freeze
  ROTATION = %w[word_hunt quiz word_hunt toon].freeze

  has_many :notifications, as: :notifiable, dependent: :destroy
  belongs_to :results_post, class_name: "Post", optional: true

  validates :night_on, presence: true, uniqueness: true
  validates :activity, inclusion: { in: ACTIVITIES.keys }
  validate :on_a_friday

  scope :upcoming, -> { where(night_on: Date.current..).order(:night_on) }

  # The row for a Friday, created with the rotation's activity.
  def self.for(date)
    find_or_create_by!(night_on: date) { |n| n.activity = ROTATION[date.cweek % ROTATION.size] }
  rescue ActiveRecord::RecordNotUnique
    find_by!(night_on: date)
  end

  def self.next_fridays(count = 4, from: Date.current)
    first = from + ((5 - from.wday) % 7)
    Array.new(count) { |i| first + (i * 7) }
  end

  def starts_at = Time.utc(night_on.year, night_on.month, night_on.day, 19)
  def ends_at = starts_at + 1.hour
  def info = ACTIVITIES.fetch(activity)
  def name = info[:name]
  def path = info[:path]
  def time_label = "8pm Lagos · 7pm London"

  # An alert made once the "live" one went out is the live one; earlier ones
  # are the 1-hour reminder. (live_sent_at is set before the live alerts.)
  def live_alert?(at) = live_sent_at.present? && at.present? && at >= live_sent_at

  def alert_text(emoji: true, at: nil)
    e = ->(s) { emoji ? s : "" }
    if live_alert?(at || Time.current)
      "#{e.("🔴 ")}Friday Night Live is on: #{name}. #{info[:pitch]} Jump in!"
    else
      "#{e.("⏰ ")}Friday Night Live starts in 1 hour (#{time_label}): #{name}. Be there!"
    end
  end

  private

  def on_a_friday
    errors.add(:night_on, "must be a Friday") if night_on && !night_on.friday?
  end
end
