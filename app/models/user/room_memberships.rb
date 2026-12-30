# frozen_string_literal: true

# Rooms a member is in, and what they do there: champions, ideas and votes,
# live joins.
module User::RoomMemberships
  extend ActiveSupport::Concern

  included do
    has_many :room_memberships, dependent: :destroy
    has_many :room_champions, dependent: :delete_all
    has_many :room_ideas, dependent: :destroy
    has_many :room_idea_votes, dependent: :destroy
    has_many :room_live_joins, dependent: :delete_all
    has_many :rooms, through: :room_memberships
  end
end
