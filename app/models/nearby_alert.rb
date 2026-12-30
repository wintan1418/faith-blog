# frozen_string_literal: true

# One "people near you" alert (see PeopleNearYou): a person who just joined
# in the member's city, or the Sunday roundup of the week's joiners.
class NearbyAlert < ApplicationRecord
  belongs_to :user
  belongs_to :subject, class_name: "User", optional: true
  has_many :notifications, as: :notifiable, dependent: :destroy

  def roundup? = kind == "roundup"

  def message(emoji: true)
    if roundup?
      extra = field.present? ? ", including #{field}" : ""
      return "#{people_count} people near you joined Brethreign this week#{extra}. See who"
    end

    name = subject&.display_name.presence || subject&.username || "Someone"
    role = subject&.professional_headline.presence
    line = role ? "#{name} (#{role.truncate(60)}) just joined Brethreign in #{city_name}." : "#{name} just joined Brethreign in #{city_name}."
    line += " You have #{mutuals_count} mutual #{mutuals_count == 1 ? 'brother or sister' : 'brethren'}." if mutuals_count.positive?
    emoji ? "#{line} Say hello 👋" : "#{line} Say hello"
  end

  def path
    return "/people/suggested?tab=near" if roundup? || subject.nil?

    "/u/#{subject.username}"
  end
end
