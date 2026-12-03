# frozen_string_literal: true

# Runs at the start of Product Hunt launch day (config/recurring.yml) and posts
# the announcement and inbox messages once (ProductHuntDay.announce!).
class ProductHuntDayJob < ApplicationJob
  queue_as :bulk

  def perform
    return unless ProductHuntDay.live?

    ProductHuntDay.announce!
  end
end
