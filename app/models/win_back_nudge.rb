# frozen_string_literal: true

# One "We missed you" nudge to a member who drifted away (see WinBack).
# items: up to three things they actually missed, each {text, path}.
class WinBackNudge < ApplicationRecord
  belongs_to :user
  has_many :notifications, as: :notifiable, dependent: :destroy

  validates :sent_on, presence: true

  # The alert line: the first thing they missed, else a gentle hello.
  def message
    first = Array(items).first
    first ? "We missed you 💚 #{first['text']}" : "We missed you on Brethreign 💚 Come see what's new."
  end

  def path = Array(items).first&.dig("path").presence || "/feed"
end
