# frozen_string_literal: true

# Brethreign's "day" for things everyone shares at once (the verse of the
# day, the golden breath): it turns over at midnight in Lagos, the same as
# the Daily Bible, not at midnight UTC (11pm in Lagos).
module LagosDay
  ZONE = "Africa/Lagos"

  def self.today = Time.current.in_time_zone(ZONE).to_date
end
