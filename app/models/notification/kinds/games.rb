# frozen_string_literal: true

# Playing and reading together: quiz matches, Fellowship and Friday Night Live.
class Notification::Kinds::Games < Notification::Kind
  kind :quiz_duel_invite, icon: "trophy", path: -> { routes.quiz_duel_path(notifiable) } do
    "#{actor_name} wants a live #{notifiable.try(:game_name) || 'Bible Quiz'} match. Tap to play"
  end

  kind :fellowship_invite, icon: "users", path: -> { routes.fellowship_game_path(notifiable) } do
    "#{actor_name} wants to read a passage with you in Fellowship. Tap to join"
  end

  kind :fellowship_prayed, icon: "handshake", path: -> { routes.fellowship_game_path(notifiable) } do
    "#{actor_name} prayed for you after your Fellowship#{e(" 🙏")}"
  end

  kind :friday_night_live, icon: "trophy", path: -> { notifiable.try(:path).presence || routes.games_path } do
    notifiable.try(:alert_text, emoji: emoji, at: created_at).presence || "Friday Night Live is on Brethreign"
  end
end
