# frozen_string_literal: true

# A finished stage of a Tech Bro pathway (see Pathways).
class PathwayProgress < ApplicationRecord
  belongs_to :user

  validates :pathway, inclusion: { in: ->(_) { Pathways.slugs } }
  validates :stage, inclusion: { in: 1..4 }
  validates :stage, uniqueness: { scope: %i[user_id pathway] }
end
