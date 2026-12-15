# frozen_string_literal: true

class CommunityPollVote < ApplicationRecord
  belongs_to :poll, class_name: "CommunityPoll", foreign_key: :community_poll_id
  belongs_to :option, class_name: "CommunityPollOption", foreign_key: :community_poll_option_id, counter_cache: :votes_count
  belongs_to :user

  validates :user_id, uniqueness: { scope: :community_poll_id }
end
