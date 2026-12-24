# frozen_string_literal: true

# A kind streak: the days in a row someone showed up, by breathing (a post),
# replying to someone, or praying for someone. Built-in rest: one missed
# day each week (Monday to Sunday) doesn't break it, and today never
# breaks it (the day isn't over). Only the member sees it.
#
#   streak = GentleStreak.for(user)
#   streak.days      # => 21, days they showed up in the run
#   streak.week      # => [:done, :done, :rest, :done, :today, :later, :later]
#   streak.milestone # => 21 when today's count is exactly a milestone
class GentleStreak
  MILESTONES = [ 7, 21, 40, 100 ].freeze
  LOOKBACK = 160 # days of activity read: past the longest milestone, with room for rest days

  attr_reader :days, :week, :rest_days, :today_done

  def self.for(user, today: nil)
    new(user, today: today)
  end

  def initialize(user, today: nil)
    @zone = ActiveSupport::TimeZone[MemberTimeZone.for(user)] || Time.zone
    @today = today || Time.current.in_time_zone(@zone).to_date
    @active = active_dates(user)
    @today_done = @active.include?(@today)
    @rest_days = Set.new
    @days = count_run
    @week = this_week
  end

  def milestone
    MILESTONES.include?(days) && today_done ? days : nil
  end

  def next_milestone
    MILESTONES.find { |m| m > days }
  end

  def any? = days.positive?

  private

  # Walk back from today: an active day counts, one missed day a week is
  # rest, a second missed day in the same week ends the run.
  def count_run
    count = 0
    rested = Set.new
    day = @today
    day -= 1 unless @today_done # today isn't over: it can't break anything
    (LOOKBACK - 1).times do
      if @active.include?(day)
        count += 1
      else
        week = day.beginning_of_week
        break if rested.include?(week) || count.zero? && !@active.include?(day - 1)

        rested << week
        @rest_days << day
      end
      day -= 1
    end
    count
  end

  def this_week
    (@today.beginning_of_week..@today.end_of_week).map do |day|
      if @active.include?(day) then :done
      elsif day == @today then :today
      elsif day > @today then :later
      elsif @rest_days.include?(day) then :rest
      else :missed
      end
    end
  end

  def active_dates(user)
    since = (@today - LOOKBACK).beginning_of_day.in_time_zone(@zone)
    stamps = []
    stamps.concat user.posts.published.where(created_at: since..).pluck(:created_at)
    stamps.concat Comment.where(user_id: user.id, deleted_at: nil, created_at: since..).pluck(:created_at)
    stamps.concat PrayerIntercession.where(user_id: user.id, created_at: since..).pluck(:created_at)
    stamps.concat CommunityPrayerAmen.where(user_id: user.id, created_at: since..).pluck(:created_at)
    stamps.to_set { |t| t.in_time_zone(@zone).to_date }
  end
end
