# frozen_string_literal: true

# Fans the weekly digest out across the user base. Runs every day
# (config/recurring.yml) and sends to a seventh of the members each time
# (their id's weekday), so everyone still gets one a week but the sending is
# spread out and stays inside the daily email allowance (EmailBudget). Each
# user's mailer is its own Solid Queue job so one slow or failing send can't
# block the rest.
class WeeklyDigestFanoutJob < ApplicationJob
  queue_as :fanout

  def perform(day = Date.current)
    User.where(active: true)
        .where("users.id % 7 = ?", day.wday)
        .where(email_notifications_enabled: true)
        .where.not(email: [ nil, "" ])
        .find_each(batch_size: 200) do |user|
      WeeklyDigestMailer.with(user: user).weekly_digest.deliver_later
    end
  end
end
