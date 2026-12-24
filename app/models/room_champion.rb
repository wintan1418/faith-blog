# frozen_string_literal: true

# A member a Room's hosts picked as a champion for one month: someone who
# keeps the Room kind and useful. The badge shows for that month only.
class RoomChampion < ApplicationRecord
  PER_ROOM = 3 # champions a Room can have in one month

  belongs_to :room
  belongs_to :user
  belongs_to :chosen_by, class_name: "User", optional: true # nil once that host leaves Brethreign

  validates :month, presence: true
  validates :user_id, uniqueness: { scope: %i[room_id month], message: "is already a champion this month" }
  validates :note, length: { maximum: 80 }
  validate :room_has_space, on: :create
  validate :member_of_room, on: :create

  before_validation { self.month ||= RoomChampion.this_month }

  scope :current, -> { where(month: this_month) }

  def self.this_month = Time.zone.today.beginning_of_month

  # Hosts are the Room's moderators; staff can choose in any Room.
  def self.can_choose?(user, room)
    return false unless user

    user.admin_or_moderator? || room.user_is_moderator?(user)
  end

  private

  def room_has_space
    return unless room && RoomChampion.where(room: room, month: month).count >= PER_ROOM

    errors.add(:base, "A Room can have #{PER_ROOM} champions a month")
  end

  def member_of_room
    return unless room && user
    return if room.room_memberships.exists?(user: user)

    errors.add(:user, "needs to be a member of this Room")
  end
end
