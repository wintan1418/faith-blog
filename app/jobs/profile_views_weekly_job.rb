# frozen_string_literal: true

# Hourly: the Monday "people viewed your profile" alert, at 10am in each
# member's own time zone (see ProfileViews.run_weekly!).
class ProfileViewsWeeklyJob < ApplicationJob
  queue_as :bulk

  def perform = ProfileViews.run_weekly!
end
