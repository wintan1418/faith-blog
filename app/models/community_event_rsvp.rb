# frozen_string_literal: true

class CommunityEventRsvp < ApplicationRecord
  belongs_to :event, class_name: "CommunityEvent", foreign_key: :community_event_id
  belongs_to :user

  enum :answer, { going: 0, maybe: 1, not_going: 2 }

  validates :user_id, uniqueness: { scope: :community_event_id }
end
