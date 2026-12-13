# frozen_string_literal: true

# Something a member needs ("an introduction to a designer") or can give
# ("I can review your pitch"). Open until its author closes it.
class CommunityAsk < ApplicationRecord
  belongs_to :community
  belongs_to :user

  enum :kind, { ask: 0, offer: 1 }, prefix: :is, validate: true

  validates :title, presence: true, length: { maximum: 120 }
  validates :details, length: { maximum: 1000 }, allow_blank: true

  scope :open_ones, -> { where(closed_at: nil).order(created_at: :desc) }
  scope :closed_ones, -> { where.not(closed_at: nil).order(closed_at: :desc) }

  def closed? = closed_at.present?

  after_create_commit :announce

  private

  # Tell the community in the stream (in an "Asks" channel when there is one),
  # which also sends the usual new-post alert.
  def announce
    channel = community.channels.find_by(slug: "asks")
    lead = is_offer? ? "Offer" : "Ask"
    community.breaths.create(user: user, channel: channel, body: [ "#{lead}: #{title}", details.presence ].compact.join("\n\n"))
  rescue StandardError => e
    Rails.logger.error("[CommunityAsk] announce failed for #{id}: #{e.class}: #{e.message}")
  end
end
