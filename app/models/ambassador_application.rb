# frozen_string_literal: true

# Someone offering to share Brethreign where they are: schools, churches,
# communities, workplaces and organisations. From /ambassadors (each nation's
# flyer has its own QR code, e.g. /ambassadors?country=GH&ref=flyer).
class AmbassadorApplication < ApplicationRecord
  # The nations the campaign flyers go to first; anyone can pick "Another country".
  COUNTRIES = {
    "NG" => "Nigeria", "GH" => "Ghana", "KE" => "Kenya", "ZA" => "South Africa",
    "UG" => "Uganda", "ZW" => "Zimbabwe", "CM" => "Cameroon", "RW" => "Rwanda",
    "GB" => "United Kingdom", "US" => "United States", "CA" => "Canada", "AU" => "Australia",
    "IE" => "Ireland", "NZ" => "New Zealand", "XX" => "Another country"
  }.freeze

  REACH = {
    "schools" => "Schools and universities",
    "churches" => "Churches and fellowships",
    "communities" => "Communities and neighbourhoods",
    "workplaces" => "Workplaces and organisations",
    "online" => "Online (my socials, groups and channels)"
  }.freeze

  enum :status, { fresh: 0, contacted: 1, active: 2, declined: 3 }, prefix: :status

  belongs_to :user, optional: true

  normalizes :email, with: ->(e) { e.to_s.strip.downcase }
  normalizes :name, :city, :phone, with: ->(v) { v.to_s.strip.presence }

  validates :name, presence: true, length: { maximum: 120 }
  validates :email, presence: true, length: { maximum: 255 }, format: { with: URI::MailTo::EMAIL_REGEXP }
  validates :country, inclusion: { in: COUNTRIES.keys, message: "needs choosing" }
  validates :phone, length: { maximum: 40 }, allow_blank: true
  validates :city, length: { maximum: 120 }, allow_blank: true
  validates :message, length: { maximum: 1_000 }, allow_blank: true
  validate :reach_is_known

  before_validation { self.reach = Array(reach).compact_blank.uniq & REACH.keys }

  scope :newest_first, -> { order(created_at: :desc) }

  BADGE = "ambassador"

  # Marking someone Active gives them the Ambassador badge on their profile;
  # any other status takes it off (unless another active sign-up is theirs).
  # Someone who signed up signed out is matched to their account by email.
  after_save_commit :sync_badge, if: -> { saved_change_to_status? || saved_change_to_user_id? }

  # When a volunteer later joins with the same email (User after_create).
  def self.claim_for(user)
    where(user_id: nil, email: user.email.to_s.strip.downcase).find_each { |a| a.update!(user: user) }
  end

  def country_name = COUNTRIES[country]
  def reach_names = reach.map { |r| REACH[r] }

  def self.country_counts = group(:country).count.sort_by { |_, n| -n }.to_h

  def sync_badge
    if user_id.nil? && (match = User.find_by(email: email))
      update_column(:user_id, match.id)
      self.user = match
    end
    return unless user

    if status_active?
      UserBadge.check!(user)
    elsif !AmbassadorApplication.status_active.where(user_id: user_id).exists?
      user.user_badges.where(slug: BADGE).destroy_all
    end
  end

  private

  def reach_is_known
    errors.add(:reach, "needs at least one place you can share") if reach.empty?
  end
end
