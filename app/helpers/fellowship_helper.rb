# frozen_string_literal: true

module FellowshipHelper
  # "2h ago" under a connection on the start screen, or "Connected" when
  # they keep their online status to themselves.
  def fellowship_seen_label(user)
    return "Connected" unless user.show_online_status?
    return "A while ago" if user.last_seen_at.blank?

    diff = Time.current - user.last_seen_at
    if diff < 1.hour then "#{[ (diff / 60).to_i, 1 ].max}m ago"
    elsif diff < 1.day then "#{(diff / 3600).to_i}h ago"
    elsif diff < 7.days then "#{(diff / 86_400).to_i}d ago"
    else "A while ago"
    end
  end
end
