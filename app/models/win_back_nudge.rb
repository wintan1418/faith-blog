# frozen_string_literal: true

# One "We missed you" nudge to a member who drifted away (see WinBack).
# items: up to three things they actually missed, each {text, path}.
class WinBackNudge < ApplicationRecord
  belongs_to :user
  has_many :notifications, as: :notifiable, dependent: :destroy

  validates :sent_on, presence: true

  def catch_up? = tier == "catch_up"

  # The alert line. A day away: the two most personal things, plainly.
  # Longer: "We missed you" with the first thing they missed.
  def message(emoji: true)
    list = Array(items)
    first = list.first
    if catch_up? && first
      second = list.second
      line = second ? "#{first['text']}, and #{second['text']}" : first["text"]
      return "Since you were last on: #{line}. Come see"
    end
    heart = emoji ? " 💚" : ""
    first ? "We missed you#{heart} #{first['text']}" : "We missed you on Brethreign#{heart} Come see what's new."
  end

  # The email subject: what happened, else the hello.
  def subject_for(user)
    if catch_up? && (first = Array(items).first)
      "#{first['text'].upcase_first} on Brethreign"
    else
      "We missed you on Brethreign, #{user.display_name} 💚"
    end
  end

  def path = Array(items).first&.dig("path").presence || "/feed"
end
