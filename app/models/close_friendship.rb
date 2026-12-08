# frozen_string_literal: true

# A member's "Close friends" list, for statuses meant only for them.
class CloseFriendship < ApplicationRecord
  MAX = 300

  belongs_to :user
  belongs_to :friend, class_name: "User"

  validates :friend_id, uniqueness: { scope: :user_id }
  validate { errors.add(:friend, "can't be you") if friend_id == user_id }
  validate(on: :create) { errors.add(:base, "Your close friends list is full") if user && CloseFriendship.where(user_id: user_id).count >= MAX }
end
