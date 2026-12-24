# frozen_string_literal: true

# Wording for send later: "Tomorrow 8:00 am ltf_ada's time (2:00 am yours)".
module ScheduledMessagesHelper
  # When it goes out, in their time if you may see it (and yours beside it).
  def scheduled_when(scheduled, viewer = current_user)
    recipient = scheduled.recipient
    theirs = recipient && visible_local_zone(recipient, viewer)
    mine = viewer.local_zone || Time.zone
    at = scheduled.send_at

    return day_and_time(at, mine) unless theirs && at.in_time_zone(theirs).utc_offset != at.in_time_zone(mine).utc_offset

    "#{day_and_time(at, theirs)} #{recipient.display_name}'s time (#{local_clock_text(at.in_time_zone(mine))} yours)"
  end

  # "Today 8:00 am", "Tomorrow 8:00 am", "Fri 9:00 am", "Jan 12, 9:00 am"
  def day_and_time(at, zone)
    local = at.in_time_zone(zone)
    today = Time.current.in_time_zone(zone).to_date
    day = case (local.to_date - today).to_i
    when 0 then "Today"
    when 1 then "Tomorrow"
    when 2..6 then local.strftime("%a")
    else local.strftime("%b %-d,")
    end
    "#{day} #{local_clock_text(local)}"
  end

  # The night nudge in the composer, when it's 10 pm to 7 am for them and you
  # may see their time: { zone:, morning: } or nil.
  def send_later_nudge(recipient)
    zone = recipient && visible_local_zone(recipient)
    return unless zone && recipient.local_night?(Time.current.in_time_zone(zone))

    { zone: zone, morning: ScheduledMessage.next_morning(zone) }
  end
end
