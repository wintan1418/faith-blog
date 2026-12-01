# frozen_string_literal: true

# /grateful: #31DaysOfGrateful. Anyone can look; members post one thing
# they're grateful for each day of December (missed days can be filled in).
class GratefulController < ApplicationController
  before_action :authenticate_user!, only: :create
  member_rate_limit to: 20, within: 10.minutes, only: :create, name: "grateful"

  def show
    @today = Gratitude.day_today
    @year = Gratitude.year
    @open_through = @today.positive? ? @today : Gratitude::DAYS
    @day = params[:day].to_i
    @day = @today.positive? ? @today : Gratitude::DAYS unless @day.between?(1, @open_through)
    @mine = Gratitude.entries_for(current_user, year: @year).index_by(&:day)
    @entry = @mine[@day]
    @streak = Gratitude.streak(@mine.keys, @today.positive? ? @today : Gratitude::DAYS)
    entries = GratitudeEntry.where(year: @year)
    @people_today = entries.where(day: @today).distinct.count(:user_id) if @today.positive?
    @people = entries.distinct.count(:user_id)
    @thanks = entries.count
    @wall = entries.visible.newest.includes(:user).limit(40)
  end

  def create
    day = params[:day].to_i
    day = Gratitude.day_today unless day.between?(1, Gratitude.day_today)
    body = params[:body].to_s
    if Gratitude.live? && day.positive?
      GratitudeEntry.post!(user: current_user, day: day, body: body)
      UserBadge.check!(current_user)
      redirect_to grateful_path(day: day, posted: 1, anchor: "today"), notice: "Thank you for sharing. Now share your card 🙏"
    else
      redirect_to grateful_path, alert: "The challenge runs through December."
    end
  rescue ActiveRecord::RecordInvalid => e
    redirect_to grateful_path(day: day, anchor: "today"), alert: e.record.errors.full_messages.to_sentence
  end
end
