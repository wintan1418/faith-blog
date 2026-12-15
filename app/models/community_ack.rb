# frozen_string_literal: true

# "Seen": one member's acknowledgement of a must-read message.
class CommunityAck < ApplicationRecord
  belongs_to :breath, class_name: "CommunityBreath", foreign_key: :community_breath_id, inverse_of: :acks
  belongs_to :user

  validates :user_id, uniqueness: { scope: :community_breath_id }
end
