# frozen_string_literal: true

# One line of an event's sign-up list ("Bring drinks", "Lead worship",
# "Usher, second service"). A member takes it; they or a leader free it.
class CommunityEventSlot < ApplicationRecord
  MAX = 12

  belongs_to :event, class_name: "CommunityEvent", foreign_key: :community_event_id, inverse_of: :slots
  belongs_to :user, optional: true

  validates :label, presence: true, length: { maximum: 80 }

  def taken? = user_id.present?
end
