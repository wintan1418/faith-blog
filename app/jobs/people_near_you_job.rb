# frozen_string_literal: true

# Hourly: "just joined near you" and the Sunday roundup (see PeopleNearYou).
class PeopleNearYouJob < ApplicationJob
  queue_as :bulk

  def perform = PeopleNearYou.run!
end
