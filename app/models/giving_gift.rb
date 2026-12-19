# frozen_string_literal: true

# A gift sent outside the card checkout: Venmo or a bank transfer from /give.
# The giver reports it ("I've sent it"), an admin confirms it once it lands,
# and confirmed gifts count towards the phase's public progress on /give.
class GivingGift < ApplicationRecord
  CURRENCIES = { "USD" => "$", "EUR" => "€", "GBP" => "£", "NGN" => "₦" }.freeze
  # How it was sent: the tabs on /give, plus card and other.
  METHODS = {
    "venmo" => [ "Venmo", "USD" ], "cashapp" => [ "Cash App", "USD" ], "usd" => [ "US bank transfer", "USD" ], "eur" => [ "Euro transfer", "EUR" ],
    "gbp" => [ "UK transfer", "GBP" ], "ngn" => [ "Naira transfer", "NGN" ], "card" => [ "Card", "USD" ], "other" => [ "Other", "USD" ]
  }.freeze
  STATUSES = %w[reported confirmed declined].freeze

  belongs_to :user, optional: true
  belongs_to :recorded_by, class_name: "User", optional: true

  validates :currency, inclusion: { in: CURRENCIES.keys }
  validates :via, inclusion: { in: METHODS.keys }
  validates :status, inclusion: { in: STATUSES }
  validates :amount_minor, numericality: { greater_than: 0, less_than: 10_000_000_00 }
  validates :usd_cents, numericality: { greater_than: 0 }, if: :confirmed?
  validates :name, length: { maximum: 80 }
  validates :email, format: { with: URI::MailTo::EMAIL_REGEXP }, allow_blank: true
  validates :message, length: { maximum: 500 }

  scope :confirmed, -> { where(status: "confirmed") }
  scope :reported, -> { where(status: "reported") }
  scope :in_phase, ->(phase) { where(phase: phase) }

  # The phase now being raised for, and its goal in US dollars (config/giving.yml).
  def self.current_phase = Donation.transfer.dig("next", "phase") || 1
  def self.goal_usd = Donation.transfer.dig("next", "total").to_i

  Progress = Data.define(:phase, :raised_usd, :goal_usd, :gifts, :updated_at) do
    def percent = goal_usd.positive? ? [ (raised_usd * 100.0 / goal_usd), 100 ].min : 0
    def any? = gifts.positive?
  end

  def self.progress(phase = current_phase)
    gifts = confirmed.in_phase(phase)
    Progress.new(phase: phase, raised_usd: gifts.sum(:usd_cents) / 100, goal_usd: goal_usd,
                 gifts: gifts.count, updated_at: gifts.maximum(:confirmed_at))
  end

  def amount = amount_minor && amount_minor / 100.0

  def amount=(value)
    self.amount_minor = value.present? ? (value.to_s.delete(",").to_d * 100).round : nil
  end

  def usd=(value)
    self.usd_cents = value.present? ? (value.to_s.delete(",").to_d * 100).round : nil
  end

  def usd = usd_cents && usd_cents / 100.0

  def confirmed? = status == "confirmed"
  def via_label = METHODS.dig(via, 0)

  def display_amount = money(amount, CURRENCIES[currency])
  def display_usd = money(usd, "$")

  # On /give: the first name only if they chose to show it.
  def public_name
    show_name && name.present? ? name.split.first : "A giver"
  end

  # Confirming needs its US-dollar value; a gift in dollars already has it.
  def confirm!(by:, usd: nil, received_on: nil)
    self.usd = usd if usd.present?
    self.usd_cents ||= amount_minor if currency == "USD"
    update!(status: "confirmed", confirmed_at: Time.current, recorded_by: by,
            received_on: received_on.presence || self.received_on || Date.current)
  end

  private

  def money(value, symbol)
    return "" unless value

    "#{symbol}#{ActiveSupport::NumberHelper.number_to_delimited(value % 1 == 0 ? value.to_i : format('%.2f', value))}"
  end
end
