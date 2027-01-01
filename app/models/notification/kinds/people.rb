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

  kind :birthday, icon: "cake", path: :greeting_or_profile_path do
    "#{e("🎂 ")}It's #{actor_name('a brother or sister')}'s birthday today. Wish them well!"
  end

  # The 1st of the month (WorkAnniversaryNotificationsJob): notifiable is the
  # role (Experience). Your own reads as a nudge to celebrate it; a
  # connection's opens a chat with the congratulations typed in.
  kind :work_anniversary, icon: "award", path: :work_anniversary_path do
    if own_work_anniversary?
      "#{e("🎉 ")}You mark #{work_anniversary_years} at #{work_anniversary_org} this month. Celebrate it!"
    else
      "#{e("🎉 ")}Congratulate #{actor_name('a brother or sister')} on #{work_anniversary_years} at #{work_anniversary_org}"
    end
  end

  kind :contact_shared, icon: "mail", path: -> { routes.brethren_card_path(actor.username) } do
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
    notifiable.try(:message).presence || "Someone near you joined Brethreign"
  end

  private

  def own_work_anniversary? = actor_id.present? && actor_id == notification.user_id

  def work_anniversary_count
    start = notifiable.try(:start_on)
    start ? [ (created_at || Time.current).to_date.year - start.year, 1 ].max : 1
  end

  def work_anniversary_years = ActionController::Base.helpers.pluralize(work_anniversary_count, "year")

  def work_anniversary_org = notifiable.try(:organization).presence || "work"

  def work_anniversary_path
    if own_work_anniversary?
      routes.new_milestone_path(kind: "work_anniversary", years: work_anniversary_count, org: notifiable.try(:organization))
    else
      greeting_or_profile_path
    end
  end

  # Birthdays and anniversaries: a chat with the greeting ready to send
  # (GreetingsController); an unsaved alert (previews, tests) links the profile.
  def greeting_or_profile_path
    return routes.greeting_path(notification.id) if notification.persisted?

    actor ? routes.user_path(actor.username) : routes.notifications_path
  end
end
