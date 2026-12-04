# frozen_string_literal: true

# "I'm there" or "Watching from home": one per member per Live Moment.
class LiveCheckin < ApplicationRecord
  KINDS = %w[there home].freeze

  belongs_to :live_event
  belongs_to :user

  validates :kind, inclusion: { in: KINDS }
  validates :user_id, uniqueness: { scope: :live_event_id }

  after_commit -> { live_event.broadcast_counts }
end
