# frozen_string_literal: true

class CommunityMembership < ApplicationRecord
  belongs_to :community, counter_cache: :members_count
  belongs_to :user

  enum :role, { member: 0, owner: 1 }

  validates :user_id, uniqueness: { scope: :community_id, message: "is already in this community" }
end
