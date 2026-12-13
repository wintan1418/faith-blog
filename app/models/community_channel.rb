# frozen_string_literal: true

# A named lane inside a community's stream (Wins, Asks, Prayer...), so one
# conversation does not bury another. Posts without a channel are "General".
class CommunityChannel < ApplicationRecord
  STARTERS = { "founders" => %w[Introductions Wins Asks Prayer], "workplace" => %w[Announcements Prayer] }.freeze
  LIMIT = 12

  belongs_to :community
  has_many :breaths, class_name: "CommunityBreath", foreign_key: :channel_id, dependent: :nullify

  validates :name, presence: true, length: { maximum: 30 }
  validates :slug, presence: true, uniqueness: { scope: :community_id }
  validate :under_limit, on: :create

  before_validation { self.slug = name.to_s.parameterize.presence || "channel" if slug.blank? }
  scope :ordered, -> { order(:position, :id) }

  def to_param = slug

  private

  def under_limit
    errors.add(:base, "A community can have up to #{LIMIT} channels.") if community && community.channels.count >= LIMIT
  end
end
