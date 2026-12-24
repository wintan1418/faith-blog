# frozen_string_literal: true

# Quiet hours protect the person receiving: from 10 pm to 7 am their time (by
# default, changeable in Notification settings) pushes and emails wait, and
# land together as one summary when the window ends. The in-app list and the
# inbox still update at once; only the buzz waits.
module QuietHours
  extend ActiveSupport::Concern

  HOURS = (0..23).freeze

  # Tests switch this off by default so a suite run at night isn't held up by
  # the members' quiet hours; the quiet hours tests turn it back on.
  mattr_accessor :enforced, default: true

  included do
    validates :quiet_hours_start, :quiet_hours_end, inclusion: { in: HOURS }
  end

  # Their own zone, else the best guess used for other timed alerts.
  def quiet_zone
    local_zone || ActiveSupport::TimeZone[MemberTimeZone.for(self)] || ActiveSupport::TimeZone[MemberTimeZone::DEFAULT]
  end

  def in_quiet_hours?(at = Time.current)
    return false unless QuietHours.enforced && quiet_hours_enabled? && quiet_hours_start != quiet_hours_end

    hour = at.in_time_zone(quiet_zone).hour
    if quiet_hours_start < quiet_hours_end
      hour >= quiet_hours_start && hour < quiet_hours_end
    else
      hour >= quiet_hours_start || hour < quiet_hours_end
    end
  end

  # "10:00 pm to 7:00 am"
  def quiet_hours_label
    [ quiet_hours_start, quiet_hours_end ].map { |h| Time.utc(2000, 1, 1, h).strftime("%-l:%M %P") }.join(" to ")
  end
end
