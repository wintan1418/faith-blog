# frozen_string_literal: true

# A member's local time and who may see it.
#
# By default every signed-in member sees it, so you know the hour before you
# message someone new. Members can narrow it to "people I know" (members they
# follow, have messaged, or are connected with) or hide it. Guests never see
# it, and a block either way always hides it.
module LocalTimekeeping
  extend ActiveSupport::Concern

  NIGHT_STARTS = 22
  NIGHT_ENDS = 7

  VISIBILITY_OPTIONS = {
    "everyone" => { label: "Everyone on Brethreign", hint: "Any signed-in member who opens my profile or chat." },
    "people_i_know" => { label: "People I know", hint: "People I follow, message or am connected with." },
    "nobody" => { label: "Nobody", hint: "Keep my local time to myself." }
  }.freeze

  included do
    enum :local_time_visibility, { people_i_know: 0, everyone: 1, nobody: 2 }, prefix: :local_time_for

    validates :time_zone, inclusion: { in: LocalZone::NAMES }, allow_nil: true
  end

  # ActiveSupport::TimeZone, or nil when we don't know it well enough.
  def local_zone
    return @local_zone if defined?(@local_zone)

    @local_zone = LocalZone.for(self)
  end

  def local_now = local_zone && Time.current.in_time_zone(local_zone)

  def local_night?(at = local_now)
    at.present? && (at.hour >= NIGHT_STARTS || at.hour < NIGHT_ENDS)
  end

  # Saves the zone the device reported, only when it changed and the member
  # hasn't fixed one by hand.
  def report_time_zone!(name)
    return false unless time_zone_auto? && LocalZone.valid?(name) && name != time_zone

    update_column(:time_zone, name)
    time_zone_changed!
    true
  end

  # After the zone changes: forget the cached one and move the Bible reminder.
  def time_zone_changed!
    remove_instance_variable(:@local_zone) if defined?(@local_zone)
    BibleHabit.follow_zone!(self)
  end

  # Whether this viewer may see this member's local time. `audience` is an
  # optional LocalTimeAudience for the viewer, to check many members at once.
  def local_time_visible_to?(viewer, audience: nil)
    return false unless viewer
    return true if viewer.id == id
    return false if local_time_for_nobody?

    audience ||= LocalTimeAudience.new(viewer)
    return false if audience.blocked?(self)

    local_time_for_everyone? || audience.knows?(self)
  end
end
