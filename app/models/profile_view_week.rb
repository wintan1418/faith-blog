# frozen_string_literal: true

# The Monday alert: how many people viewed a member's profile last week.
class ProfileViewWeek < ApplicationRecord
  belongs_to :user
  has_many :notifications, as: :notifiable, dependent: :destroy

  def message
    line = "#{views_count} people viewed your profile this week"
    line += ", #{top_city_count} from #{top_city}" if top_city.present? && top_city_count >= 2
    line
  end

  def path = "/me/profile-views"
end
