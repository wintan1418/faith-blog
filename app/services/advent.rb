# frozen_string_literal: true

# Advent on Brethreign: 24 doors, one a day from 1 December (Lagos date),
# each with a verse, a carol and one small act of kindness (config/advent.yml).
module Advent
  Door = Data.define(:day, :ref, :verse, :carol, :act) do
    def carol_url = "https://www.youtube.com/results?search_query=#{CGI.escape("#{carol} carol")}"
  end

  module_function

  def doors
    @doors ||= YAML.load_file(Rails.root.join("config/advent.yml")).each_with_index.map do |d, i|
      Door.new(day: i + 1, ref: d["ref"], verse: d["verse"], carol: d["carol"], act: d["act"])
    end.freeze
  end

  def door(day)
    doors[day.to_i - 1] if day.to_i.between?(1, doors.size)
  end

  def today = Time.current.in_time_zone("Africa/Lagos").to_date

  # Today's door number (1-24) in Advent, 25 after Christmas Eve, 0 before.
  def opened_through(date = today)
    return 0 unless date.month == 12
    [ date.day, 25 ].min
  end

  def live?(date = today) = date.month == 12 && date.day <= 24

  # "23 days to Christmas" for door 2, "Christmas Eve" for door 24.
  def countdown_label(day)
    left = 25 - day.to_i
    return "Christmas Eve" if left == 1
    "#{left} days to Christmas"
  end
  def days_to_christmas(date = today) = (Date.new(date.year, 12, 25) - date).to_i
end
