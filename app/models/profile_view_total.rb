# frozen_string_literal: true

# Profile views older than 90 days, as a count per day (no names kept).
class ProfileViewTotal < ApplicationRecord
  belongs_to :viewed, class_name: "User"
end
