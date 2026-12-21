# frozen_string_literal: true

# "Brethreign today": pick the day's best cards and make a short vertical
# video to share on other platforms. The video is drawn in the browser.
class Admin::TrailersController < ApplicationController
  before_action :authenticate_user!
  before_action -> { authenticate_staff_area!(:social) } # admins, and the team's social media person
  layout "admin"

  def show
    @trailer = TodayTrailer.new(sharer: current_user, urls: self)
  end
end
