# frozen_string_literal: true

# Bits for the profile card (users/peek): the breath streak and the line of
# recent activity under its pulse. Only facts the app has; a fragment it
# doesn't know is left out.
module PeekHelper
  PULSE_POST_WINDOW = 30.days
  PULSE_PRAYER_WINDOW = 7.days
  # Faces on the back of the card show up to UsersController::PEEK_MUTUALS;
  # the line under them names the first few.
  MUTUAL_NAMES = 3

  # The streak still running: breathed today or yesterday.
  def peek_streak_days(user)
    days = user.current_breath_streak.to_i
    return 0 unless days.positive? && user.streak_updated_on.present?

    user.streak_updated_on >= Date.current - 1 ? days : 0
  end

  # "Online now · posted today · prayed for someone 2h ago", or nil.
  # Prayer times show only for members who share their online status.
  def peek_pulse(user)
    parts = []
    parts << "online now" if user.visible_online?

    posted = user.posts.published.named.maximum(:published_at)
    parts << "posted #{peek_ago(posted)}" if posted && posted > PULSE_POST_WINDOW.ago

    if user.show_online_status?
      prayed = user.prayer_intercessions.maximum(:created_at)
      parts << "prayed for someone #{peek_ago(prayed)}" if prayed && prayed > PULSE_PRAYER_WINDOW.ago
    end

    parts.join(" · ").upcase_first.presence
  end

  # "just now", "5m ago", "2h ago", "yesterday", "3d ago".
  def peek_ago(time)
    seconds = (Time.current - time).to_i
    if seconds < 60 then "just now"
    elsif seconds < 3600 then "#{seconds / 60}m ago"
    elsif seconds < 86_400 then "#{seconds / 3600}h ago"
    elsif seconds < 172_800 then "yesterday"
    else "#{seconds / 86_400}d ago"
    end
  end

  # "Ama, Kofi, Grace" for the faces on the back of the card.
  def peek_mutual_names(mutuals)
    mutuals.map(&:display_name).to_sentence(words_connector: ", ", two_words_connector: ", ", last_word_connector: ", ")
  end

  def peek_card_number(user) = format("No. %04d", user.id)
end
