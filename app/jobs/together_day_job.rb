# frozen_string_literal: true

# 21 Days Together, 1-21 January 2027. "morning" (05:00 UTC, 6am Lagos):
# the Brethreign page posts the day and everyone hears about it. "evening"
# (17:00 UTC, 6pm Lagos): a nudge to members taking part who haven't done
# today's day yet. Each step runs once a day, even if the job runs twice.
class TogetherDayJob < ApplicationJob
  queue_as :default

  def perform(step = "morning")
    step.to_s == "evening" ? Together.evening! : Together.morning!
  end
end
