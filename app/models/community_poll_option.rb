# frozen_string_literal: true

class CommunityPollOption < ApplicationRecord
  belongs_to :poll, class_name: "CommunityPoll", foreign_key: :community_poll_id, inverse_of: :options
  has_many :votes, class_name: "CommunityPollVote", dependent: :destroy

  validates :text, presence: true, length: { maximum: 80 }
end
