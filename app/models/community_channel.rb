# frozen_string_literal: true

# A named lane inside a community's stream (Wins, Asks, Prayer...), so one
# conversation does not bury another. Posts without a channel are "General".
#
# A channel can be announcement-only (only owners, admins and moderators
# post; everyone can still reply and react), and it can be private (only the
# people added to it, plus the owner and admins, can see it at all).
class CommunityChannel < ApplicationRecord
  STARTERS = { "founders" => %w[Introductions Wins Asks Prayer], "workplace" => %w[Announcements Prayer] }.freeze
  LIMIT = 20

  belongs_to :community
  has_many :breaths, class_name: "CommunityBreath", foreign_key: :channel_id, dependent: :nullify
  has_many :channel_members, class_name: "CommunityChannelMember", dependent: :destroy
  has_many :people, through: :channel_members, source: :user

  enum :posting, { everyone: 0, leaders: 1 }, prefix: :posting

  validates :name, presence: true, length: { maximum: 30 }
  validates :slug, presence: true, uniqueness: { scope: :community_id }
  validate :under_limit, on: :create

  before_validation { self.slug = name.to_s.parameterize.presence || "channel" if slug.blank? }
  scope :ordered, -> { order(:position, :id) }

  def to_param = slug
  def announcements? = posting_leaders?

  def can_post?(membership) = membership.present? && (posting_everyone? || membership.staff?)

  # Removing a private channel must not spill its posts into General, where
  # everyone could read them: they go with it.
  def remove!
    transaction do
      breaths.destroy_all if private?
      destroy!
    end
  end

  # Who may see a private channel: the people added to it. Owners and admins
  # always can, without being listed.
  def set_people!(user_ids)
    keep = community.members.where(id: Array(user_ids).map(&:to_i)).pluck(:id)
    transaction do
      channel_members.where.not(user_id: keep).destroy_all
      (keep - channel_members.pluck(:user_id)).each { |id| channel_members.create!(user_id: id) }
    end
  end

  private

  def under_limit
    errors.add(:base, "A community can have up to #{LIMIT} channels.") if community && community.channels.count >= LIMIT
  end
end
