# frozen_string_literal: true

# Admin → Friday Night Live: the next four Fridays. Pick the activity or skip
# a week. The alerts and results run on their own (see FridayNightLive).
class Admin::FridayNightsController < ApplicationController
  before_action -> { authenticate_staff_area!(:social) } # admins, and the team's social media person
  layout "admin"

  def index
    @nights = FridayNight.next_fridays(4).map { |day| FridayNight.for(day) }
    @past = FridayNight.where(night_on: ...Date.current).order(night_on: :desc).limit(6)
  end

  def update
    night = FridayNight.find(params[:id])
    if night.night_on < Date.current || night.results_at
      redirect_to admin_friday_nights_path, alert: "That Friday is over." and return
    end

    night.update!(night_params)
    redirect_to admin_friday_nights_path, notice: night.skipped? ? "#{night.night_on.strftime('%a %b %-d')} is skipped." : "#{night.night_on.strftime('%a %b %-d')}: #{night.name}."
  end

  private

  def night_params = params.require(:friday_night).permit(:activity, :skipped)
end
