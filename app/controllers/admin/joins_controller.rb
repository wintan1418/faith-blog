# frozen_string_literal: true

# Admin → Joins: where new members come from (country, channel, platform, first page).
class Admin::JoinsController < ApplicationController
  before_action :authenticate_admin!
  layout "admin"

  def index
    @period = JoinSources::PERIODS.key?(params[:period]) ? params[:period] : "30"
    @rows = JoinSources.call(period: @period)
    @countries = JoinSources.tally(@rows) { |r| AdminDashboardStats.country_label(r.country) }
    @channels = JoinSources.tally(@rows, &:channel)
    @platforms = JoinSources.tally(@rows, &:platform)
    @landings = JoinSources.tally(@rows, &:landing).first(10)
  end
end
