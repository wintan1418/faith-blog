# frozen_string_literal: true

# A Room a member would like to see. Others vote it up; staff open the ones
# people want (which creates the Room) or set them aside.
class RoomIdea < ApplicationRecord
  OPEN_PER_MEMBER = 3 # ideas one member can have waiting at a time

  enum :status, { open: 0, opened: 1, declined: 2 }

  belongs_to :user
  belongs_to :room, optional: true
  belongs_to :decided_by, class_name: "User", optional: true
  has_many :votes, class_name: "RoomIdeaVote", dependent: :delete_all

  normalizes :name, with: ->(name) { name.to_s.squish.delete_prefix("#").strip }
  normalizes :description, with: ->(text) { text.to_s.squish.presence }

  validates :name, presence: true, length: { maximum: 60 }
  validates :description, length: { maximum: 240 }
  validate :name_is_new, on: :create
  validate :member_has_room_for_more, on: :create

  scope :ranked, -> { order(votes_count: :desc, created_at: :asc) }

  def voted_by?(user)
    user && votes.exists?(user: user)
  end

  # Open the idea: create the Room and let the person who suggested it know.
  def open_room!(by:)
    transaction do
      room = Room.create!(name: name, description: description || "Suggested by members and voted up.", room_type: :general,
                          is_public: true, position: Room.maximum(:position).to_i + 1)
      update!(status: :opened, room: room, decided_by: by, decided_at: Time.current)
      room.room_memberships.find_or_create_by!(user: user)
      Notification.create(user: user, actor: by, notifiable: self, notification_type: :room_idea_opened)
      room
    end
  end

  def decline!(by:)
    update!(status: :declined, decided_by: by, decided_at: Time.current)
  end

  private

  def name_is_new
    return if name.blank?

    taken = Room.where("lower(name) = ?", name.downcase).exists? ||
            RoomIdea.open.where("lower(name) = ?", name.downcase).exists?
    errors.add(:name, "is already a Room or an idea. Vote for it instead") if taken
  end

  def member_has_room_for_more
    return unless user && RoomIdea.open.where(user: user).count >= OPEN_PER_MEMBER

    errors.add(:base, "You have #{OPEN_PER_MEMBER} ideas waiting already")
  end
end
