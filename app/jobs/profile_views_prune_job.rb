# frozen_string_literal: true

# Nightly: profile views older than 90 days become daily totals.
class ProfileViewsPruneJob < ApplicationJob
  queue_as :bulk

  def perform = ProfileViews.prune!
end
