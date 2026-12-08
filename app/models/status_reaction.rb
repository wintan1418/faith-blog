# frozen_string_literal: true

# One reaction per person per status (tapping another one changes it).
class StatusReaction < ApplicationRecord
  belongs_to :status, counter_cache: :reactions_count
  belongs_to :user

  validates :kind, inclusion: { in: Status::REACTIONS.keys }
end
