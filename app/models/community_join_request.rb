# frozen_string_literal: true

# Someone who found a community's public page and asked to come in. The
# owner or an admin lets them in or declines; nobody joins a community
# from its public page without a leader saying yes.
class CommunityJoinRequest < ApplicationRecord
  belongs_to :community
  belongs_to :user

  validates :user_id, uniqueness: { scope: :community_id }
  validates :note, length: { maximum: 200 }
end
