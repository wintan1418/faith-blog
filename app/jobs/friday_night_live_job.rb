# frozen_string_literal: true

# Friday Night Live steps (see FridayNightLive): "remind", "live", "results".
class FridayNightLiveJob < ApplicationJob
  queue_as :bulk

  def perform(step)
    case step.to_s
    when "remind"  then FridayNightLive.remind!
    when "live"    then FridayNightLive.go_live!
    when "results" then FridayNightLive.results!
    end
  end
end
