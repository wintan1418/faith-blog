# frozen_string_literal: true

# Someone added to a private channel.
class CommunityChannelMember < ApplicationRecord
  belongs_to :channel, class_name: "CommunityChannel", foreign_key: :community_channel_id
  belongs_to :user

  validates :user_id, uniqueness: { scope: :community_channel_id }
end
