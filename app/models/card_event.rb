# frozen_string_literal: true

# One person opening, saving or scanning a member's Brethren Card, counted
# once a day each (guests by a hashed visitor key). See CardStats.
class CardEvent < ApplicationRecord
  belongs_to :owner, class_name: "User"
  belongs_to :viewer, class_name: "User", optional: true

  enum :kind, { view: 0, save: 1, scan: 2 }, prefix: :kind, validate: true

  scope :since, ->(time) { where(happened_on: time.to_date..) }
end
