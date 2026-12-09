# frozen_string_literal: true

# 06:00 UTC (7am Lagos · 6am London), 9–25 December 2026: the Brethreign page
# posts the day's carol, or the day of the 12 Days of Christmas. Runs once a
# day; a second run finds the post already there.
class ChristmasDayJob < ApplicationJob
  queue_as :default

  def perform = Christmas2026.post!
end
