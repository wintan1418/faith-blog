# frozen_string_literal: true

# The LinkedIn-style professional profile: roles, education, certifications,
# languages, portfolio and skill endorsements.
module User::ProfessionalProfile
  extend ActiveSupport::Concern

  included do
    has_many :experiences, -> { ordered }, dependent: :destroy
    has_many :educations, -> { ordered }, dependent: :destroy
    has_many :certifications, -> { ordered }, dependent: :destroy
    has_many :languages, -> { ordered }, class_name: "UserLanguage", dependent: :destroy
    has_many :portfolio_items, -> { ordered }, dependent: :destroy
    has_many :skill_endorsements, dependent: :destroy # endorsements this member received
    has_many :given_endorsements, class_name: "SkillEndorsement", foreign_key: :endorser_id, dependent: :destroy, inverse_of: :endorser
  end

  # One line under the name: the headline they wrote, or "Title at Organisation" from their current role.
  def professional_headline
    profile&.headline.presence ||
      experiences.find(&:current?)&.then { |role| "#{role.title} at #{role.organization}" }
  end

  def professional_profile?
    profile&.headline.present? || profile&.skills.present? || experiences.any? || educations.any?
  end
end
