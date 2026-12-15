# frozen_string_literal: true

# A community post someone kept to come back to. Only they see it.
class CommunitySave < ApplicationRecord
  belongs_to :breath, class_name: "CommunityBreath", foreign_key: :community_breath_id, inverse_of: :saves
  belongs_to :user

  validates :user_id, uniqueness: { scope: :community_breath_id }

  def self.toggle!(breath, user)
    existing = find_by(breath: breath, user: user)
    existing ? existing.destroy! : create!(breath: breath, user: user)
  end
end
