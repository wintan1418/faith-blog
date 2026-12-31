# frozen_string_literal: true

class YearRecap
  # Brethreign's own year, for "Together, in our first year": true totals,
  # counted once an hour.
  class Platform
    Totals = Data.define(:joined, :breaths, :prayers, :answered)

    def self.totals(year = Wrapped.year)
      Rails.cache.fetch([ "year-recap-platform", year ], expires_in: 1.hour) do
        range = Time.zone.local(year, 1, 1)..Time.zone.local(year, 12, 31).end_of_day
        Totals.new(
          joined: User.where(created_at: range).count,
          breaths: Post.published.where(published_at: range).count,
          prayers: PrayerIntercession.where(created_at: range).count,
          answered: Post.where(prayer_answered_at: range).count
        )
      end
    end
  end
end
