# frozen_string_literal: true

# One AI-written trailer for sharing a breath (Ai::Share::TrailerWriter).
# Members get FREE_TRIES per breath; super admins have no limit.
class ShareTrailer < ApplicationRecord
  FREE_TRIES = 2
  CLOSING = "Come and see."

  belongs_to :post
  belongs_to :user

  validates :body, presence: true, length: { maximum: 600 }

  scope :for, ->(user, post) { where(user: user, post: post) }

  def self.unlimited?(user) = user&.super_admin?

  # nil when unlimited.
  def self.tries_left(user, post)
    return nil if unlimited?(user)

    [ FREE_TRIES - self.for(user, post).count, 0 ].max
  end

  def self.latest(user, post) = self.for(user, post).order(:created_at, :id).last

  # What goes out: the trailer, the link, and the invitation.
  def share_text(url) = [ body, url, CLOSING ].join("\n\n")
end
