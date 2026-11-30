# frozen_string_literal: true

# Weekly: Brethreign Screen suggests a few films and series for review.
class ScreenScoutJob < ApplicationJob
  queue_as :bulk

  def perform
    picks = Bots::ScreenScout.call
    Rails.logger.info("[screen] #{picks.size} picks waiting for review")
  end
end
