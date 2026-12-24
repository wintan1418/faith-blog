# frozen_string_literal: true

# A member's local time: "10:42 pm for Ada", "4:15 pm local time, 5 hours
# behind you" and a short time in people rows. Nothing renders unless their
# zone is known and this viewer may see it.
#
# Pass `viewer:` where there is no request (inbox rows broadcast over Turbo).
module LocalTimeHelper
  # Renders the member's local time in one place: :chat, :profile, :row,
  # :card (a line on the card back), :card_entry (a dt/dd pair) or :inbox (a moon).
  def member_clock(user, place, viewer: local_time_viewer)
    zone = visible_local_zone(user, viewer)
    return unless zone

    render "local_time/clock", user: user, zone: zone, place: place, viewer: viewer,
                               now: Time.current.in_time_zone(zone)
  end

  # The member's zone if this viewer may see their local time, else nil.
  def visible_local_zone(user, viewer = local_time_viewer)
    return unless user && viewer
    return unless user.local_time_visible_to?(viewer, audience: local_time_audience(viewer))

    user.local_zone
  end

  # "10:42 pm"
  def local_clock_text(time) = time.strftime("%-l:%M %P")

  # "5 hours behind you", "5½ hours ahead of you", "same time as you".
  def local_time_difference(user, viewer)
    mine = viewer&.local_zone
    theirs = user.local_zone
    return unless mine && theirs && user.id != viewer.id

    now = Time.current
    minutes = (now.in_time_zone(theirs).utc_offset - now.in_time_zone(mine).utc_offset) / 60
    return "same time as you" if minutes.zero?

    "#{time_gap(minutes.abs)} #{minutes.negative? ? 'behind' : 'ahead of'} you"
  end

  # 300 → "5 hours", 330 → "5½ hours", 30 → "half an hour", 345 → "5 hours 45 minutes".
  def time_gap(minutes)
    hours, rest = minutes.divmod(60)
    return pluralize(hours, "hour") if rest.zero?
    return (hours.zero? ? "half an hour" : "#{hours}½ hours") if rest == 30

    [ (pluralize(hours, "hour") if hours.positive?), pluralize(rest, "minute") ].compact.join(" ")
  end

  # "Lagos (WAT)", "New York (EST)"
  def local_zone_label(zone)
    city = zone.tzinfo.identifier.split("/").last.tr("_", " ")
    "#{city} (#{Time.current.in_time_zone(zone).strftime('%Z')})"
  end

  # Choices for "My time zone": Rails' list of zones, plus the member's own if
  # it isn't one of them.
  def local_zone_options(user)
    # "(GMT+00:00) Edinburgh, London": Rails names several places per zone.
    options = ActiveSupport::TimeZone.all.group_by { |z| z.tzinfo.identifier }.map do |id, zones|
      [ "(GMT#{zones.first.formatted_offset}) #{zones.map(&:name).join(', ')}", id ]
    end
    own = user.local_zone&.tzinfo&.identifier
    options.unshift([ local_zone_label(user.local_zone), own ]) if own && options.none? { |_, id| id == own }
    options
  end

  private

  def local_time_viewer = (current_user if user_signed_in?)

  # One lookup per viewer per render, so a list of people stays a few queries.
  def local_time_audience(viewer)
    @local_time_audiences ||= {}
    @local_time_audiences[viewer.id] ||= LocalTimeAudience.new(viewer)
  end
end
