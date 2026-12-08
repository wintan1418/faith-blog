# frozen_string_literal: true

# "Mute their status": that person's statuses leave your strip (they aren't told).
class StatusMute < ApplicationRecord
  belongs_to :user
  belongs_to :muted, class_name: "User"

  validates :muted_id, uniqueness: { scope: :user_id }
  validate { errors.add(:muted, "can't be you") if muted_id == user_id }
end
