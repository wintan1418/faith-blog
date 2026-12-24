# frozen_string_literal: true

class RoomIdeaVote < ApplicationRecord
  belongs_to :room_idea, counter_cache: :votes_count
  belongs_to :user

  validates :user_id, uniqueness: { scope: :room_idea_id }
end
