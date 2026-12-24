# frozen_string_literal: true

class RoomLiveJoin < ApplicationRecord
  belongs_to :room_live_session, counter_cache: :joins_count
  belongs_to :user

  validates :user_id, uniqueness: { scope: :room_live_session_id }
end
