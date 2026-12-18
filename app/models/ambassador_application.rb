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

  def country_name = COUNTRIES[country]
  def reach_names = reach.map { |r| REACH[r] }

  def self.country_counts = group(:country).count.sort_by { |_, n| -n }.to_h

  private

  def reach_is_known
    errors.add(:reach, "needs at least one place you can share") if reach.empty?
  end
end
