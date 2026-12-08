# frozen_string_literal: true

# An address that asked not to receive outreach emails again. Checked before
# every send; never cleared by the app.
class OutreachOptOut < ApplicationRecord
  belongs_to :outreach_invite, optional: true

  before_validation { self.email = email.to_s.strip.downcase }
  validates :email, presence: true, uniqueness: { case_sensitive: false }

  def self.opted_out?(email) = email.present? && where("lower(email) = ?", email.to_s.strip.downcase).exists?
end
