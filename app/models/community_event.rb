# frozen_string_literal: true

# Something on a community's calendar: a service, a meeting, an outing.
# Members say whether they are coming; those who said yes or maybe get a
# reminder about an hour before it starts (CommunityEventReminderJob).
class CommunityEvent < ApplicationRecord
  REMIND_AHEAD = 1.hour

  belongs_to :community
  belongs_to :user
  has_many :rsvps, class_name: "CommunityEventRsvp", dependent: :destroy
  has_many :slots, -> { order(:position, :id) }, class_name: "CommunityEventSlot", dependent: :destroy, inverse_of: :event

  validates :title, presence: true, length: { maximum: 100 }
  validates :location, length: { maximum: 160 }
  validates :details, length: { maximum: 1_000 }
  validates :starts_at, presence: true
  validate :ends_after_start

  scope :upcoming, -> { where(starts_at: 3.hours.ago..).order(:starts_at) }
  scope :past, -> { where(starts_at: ...3.hours.ago).order(starts_at: :desc) }
  scope :due_a_reminder, -> { where(reminded_at: nil, starts_at: Time.current..REMIND_AHEAD.from_now) }

  after_create_commit :notify_community

  def answer_of(user) = rsvps.find { |r| r.user_id == user&.id }&.answer
  def count_of(answer) = rsvps.count { |r| r.answer == answer.to_s }

  # Check-in opens three hours before the start and stays open for a day.
  def check_in_open? = Time.current.between?(starts_at - 3.hours, starts_at + 24.hours)
  def checked_in?(user) = rsvps.any? { |r| r.user_id == user&.id && r.checked_in_at }
  def checked_in_count = rsvps.count(&:checked_in_at)

  # Mark someone present (or take it back). Someone who never answered is
  # counted as having come.
  def check_in!(user)
    rsvp = rsvps.find_or_initialize_by(user: user)
    rsvp.answer ||= :going
    rsvp.checked_in_at = rsvp.checked_in_at ? nil : Time.current
    rsvp.save!
  end

  def answer!(user, answer)
    rsvp = rsvps.find_or_initialize_by(user: user)
    rsvp.answer == answer.to_s && rsvp.persisted? ? rsvp.destroy! : rsvp.update!(answer: answer)
  end

  # One reminder each to the people coming or thinking about it.
  def remind!
    return unless update_columns(reminded_at: Time.current)

    going = rsvps.where(answer: %i[going maybe]).pluck(:user_id)
    community.audience(level: :mentions).where(id: going).find_each do |member|
      Notification.create!(user: member, actor: user, notifiable: self, notification_type: :community_event_reminder)
    rescue StandardError => e
      Rails.logger.error("[CommunityEvent] reminder failed for user #{member.id}: #{e.class}: #{e.message}")
    end
  end

  private

  def ends_after_start
    errors.add(:ends_at, "must be after the start") if ends_at && starts_at && ends_at <= starts_at
  end

  def notify_community
    community.audience(level: :everything, except: user_id).find_each do |member|
      Notification.create!(user: member, actor: user, notifiable: self, notification_type: :community_event)
    rescue StandardError => e
      Rails.logger.error("[CommunityEvent] notify failed for user #{member.id}: #{e.class}: #{e.message}")
    end
  end
end
