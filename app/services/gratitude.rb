# frozen_string_literal: true

# #31DaysOfGrateful: one thing you're grateful for, each day of December
# (config/gratitude.yml has a prompt for every day). Days follow the Lagos
# date, like Advent; members anywhere can still fill in a day they missed.
module Gratitude
  TAG = "#31DaysOfGrateful"
  DAYS = 31

  module_function

  def prompts
    @prompts ||= YAML.load_file(Rails.root.join("config/gratitude.yml")).map(&:to_s).freeze
  end

  def prompt(day)
    prompts[day.to_i - 1] if day.to_i.between?(1, DAYS)
  end

  def today = Time.current.in_time_zone("Africa/Lagos").to_date

  # Today's day of the challenge (1-31) in December, 0 otherwise.
  def day_today(date = today) = date.month == 12 ? date.day : 0

  # The challenge's year: December's, and last December's after it ends.
  def year(date = today) = date.month == 12 ? date.year : date.year - 1

  def live?(date = today) = day_today(date).positive?

  def entries_for(user, year: self.year)
    return GratitudeEntry.none unless user
    GratitudeEntry.where(user: user, year: year)
  end

  def days_done(user, year: self.year) = entries_for(user, year: year).order(:day).pluck(:day)

  # Days in a row up to today (or up to yesterday, while today is still open).
  def streak(days, today_day = day_today)
    set = days.to_set
    start = set.include?(today_day) ? today_day : today_day - 1
    count = 0
    start.downto(1) { |d| set.include?(d) ? count += 1 : break }
    count
  end

  # The words of the breath a gratitude entry posts to the feed.
  def breath_text(day, body)
    "Day #{day} of #{TAG} 🙏\n\nI'm grateful for #{body.to_s.strip.sub(/\A(i'?m |i am )?grateful for /i, '')}"
  end
end
