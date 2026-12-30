# frozen_string_literal: true

# Rooms: new posts, champions, and suggested Rooms that opened.
class Notification::Kinds::Rooms < Notification::Kind
  kind :new_post_in_room, icon: "users", path: -> { routes.room_path(notifiable.respond_to?(:room) ? notifiable.room : notifiable) } do
    "New post in a room you follow"
  end

  kind :room_champion, icon: "star", path: :room_or_list do
    "You're a champion in #{notifiable.try(:room)&.name || 'a Room'} this month#{e(" ⭐")}. Thank you for showing up for people"
  end

  kind :room_idea_opened, icon: "users", path: :room_or_list do
    "The Room you suggested is open: #{notifiable.try(:name)}#{e(" 🎉")}"
  end

  private

  def room_or_list
    room = notifiable.try(:room)
    room ? routes.room_path(room) : routes.rooms_path
  end
end
