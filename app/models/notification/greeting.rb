# frozen_string_literal: true

# The ready-to-send message behind a "Wish them well" or "Congratulate"
# alert: tapping the alert opens a chat with the person and this text already
# in the box, so one tap on Send is all it takes (GreetingsController).
class Notification::Greeting
  def self.for(notification) = new(notification).text

  def initialize(notification)
    @notification = notification
  end

  def text
    name = @notification.actor&.display_name
    return unless name

    case @notification.notification_type.to_s
    when "birthday"
      "Happy birthday, #{name}! 🎂 May this new year of yours be full of joy and grace."
    when "work_anniversary"
      return if @notification.actor_id == @notification.user_id

      role = @notification.notifiable
      years = [ (@notification.created_at || Time.current).year - role.try(:start_on)&.year.to_i, 1 ].max
      org = role.try(:organization).presence || "work"
      "Congratulations on #{ActionController::Base.helpers.pluralize(years, 'year')} at #{org}, #{name}! 🎉 More grace for the years ahead."
    end
  end
end
