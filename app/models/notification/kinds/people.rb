# frozen_string_literal: true

# One member and another: follows, connections, birthdays, endorsements,
# contact cards and who viewed your profile.
class Notification::Kinds::People < Notification::Kind
  # The follower may have deleted their account since (actor is then nil).
  kind :new_follower, icon: "userplus", path: -> { actor ? routes.user_path(actor.username) : routes.notifications_path } do
    "#{actor_name} started following you"
  end

  kind :connection_request, icon: "handshake", path: -> { routes.my_connections_path } do
    "#{actor_name} wants to know you more"
  end

  kind :connection_accepted, icon: "handshake", path: -> { routes.my_connections_path } do
    "#{actor_name} accepted your connection request"
  end

  kind :birthday, icon: "cake", path: -> { actor ? routes.user_path(actor.username) : default_path } do
    "#{e("🎂 ")}It's #{actor_name('a brother or sister')}'s birthday today. Wish them well!"
  end

  kind :contact_shared, icon: "mail", path: -> { actor ? routes.brethren_card_path(actor.username) : default_path } do
    "#{actor_name} shared their contact details with you"
  end

  kind :skill_endorsed, icon: "thumbsup", path: -> { routes.user_path(user.username, tab: "professional") } do
    "#{actor_name} endorsed you for #{notifiable.try(:skill) || 'a skill'}#{e(" 👍")}"
  end

  kind :profile_viewed, icon: "views", path: -> { routes.profile_views_path } do
    who = notifiable.try(:label) || "Someone"
    where = notifiable.try(:viewer_field).present? ? " in #{notifiable.viewer_field.downcase}" : ""
    who.start_with?("Someone") ? "#{who} viewed your profile" : "#{who}#{where} viewed your profile"
  end

  kind :profile_views_weekly, icon: "views", path: -> { routes.profile_views_path } do
    notifiable.try(:message) || "People viewed your profile this week"
  end

  kind :people_near_you, icon: "mappin", path: -> { notifiable.try(:path).presence || routes.suggested_people_path } do
    notifiable.try(:message, emoji: emoji).presence || "Someone near you joined Brethreign"
  end
end
