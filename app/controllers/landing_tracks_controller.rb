# frozen_string_literal: true

# What visitors tap on the welcome page (Join, Google, the pop-up…), counted
# as Ahoy events "Landing: <event>" so we can see which way in works.
class LandingTracksController < ApplicationController
  include FriendlyRateLimits

  EVENTS = %w[hero_join hero_google hero_browse hero_app happening sticky_join
              prompt_shown prompt_join prompt_google prompt_app prompt_dismiss
              app_shown app_store app_dismiss].freeze

  skip_before_action :verify_authenticity_token, raise: false
  member_rate_limit to: 60, within: 1.minute, only: :create, name: "landing-track", json: true, per: :ip

  def create
    event = params[:event].to_s.presence_in(EVENTS)
    ahoy.track("Landing: #{event}", label: params[:label].to_s.squish.first(40).presence) if event
    head :no_content
  end
end
