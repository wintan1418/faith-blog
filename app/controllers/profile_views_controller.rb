# frozen_string_literal: true

# "Who viewed your profile": the owner's own stats page.
class ProfileViewsController < ApplicationController
  before_action :authenticate_user!

  RANGES = [ 7, 30, 90 ].freeze

  def index
    @days = RANGES.include?(params[:days].to_i) ? params[:days].to_i : 30
    @stats = ProfileViews.stats(current_user, days: @days)
    @viewers = ProfileViews.viewers(current_user, since: @days.days.ago)
    @guests = ProfileView.where(viewed: current_user, viewer_id: nil).since(@days.days.ago).count
    @card = CardStats.totals(current_user, days: @days)
  end
end
