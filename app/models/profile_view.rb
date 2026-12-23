# frozen_string_literal: true

# One view of a member's profile (see ProfileViews). Counted once per viewer
# per day, never your own, never between blocked people. A viewer with a
# private profile, or who browses privately, is shown by company or field
# only: "Someone at Andela", "Someone in technology", else "Someone".
class ProfileView < ApplicationRecord
  SOURCES = %w[search feed card rooms profile other].freeze
  SOURCE_LABELS = {
    "search" => "Search", "feed" => "A breath in the feed", "card" => "Brethren Card",
    "rooms" => "Rooms and Communities", "profile" => "Another profile", "other" => "Elsewhere"
  }.freeze
  # Kept by name this long; older views are summed by day and the rows go.
  KEEP_NAMES = 90.days

  belongs_to :viewed, class_name: "User"
  belongs_to :viewer, class_name: "User", optional: true

  validates :viewed_on, presence: true
  validates :source, inclusion: { in: SOURCES }

  scope :since, ->(time) { where(viewed_on: time.to_date..) }
  scope :named, -> { where.not(viewer_id: nil).where(anonymous: false) }

  def guest? = viewer_id.nil?

  # What the profile's owner sees for this viewer.
  def label
    return "Someone" if guest?
    return viewer.display_name.presence || viewer.username unless anonymous?

    ProfileView.anonymous_label(company: viewer_company, field: viewer_field)
  end

  def self.anonymous_label(company:, field:)
    return "Someone at #{company}" if company.present?
    return "Someone in #{field.downcase}" if field.present?

    "Someone"
  end

  def source_label = SOURCE_LABELS.fetch(source, "Elsewhere")
end
