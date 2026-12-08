# frozen_string_literal: true

# One row per person who opened a status (the author sees "Seen by N").
class StatusView < ApplicationRecord
  belongs_to :status, counter_cache: :views_count
  belongs_to :viewer, class_name: "User"
end
