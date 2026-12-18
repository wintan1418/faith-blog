# frozen_string_literal: true

# /ambassadors: volunteers who'll share Brethreign in their schools, churches,
# communities and organisations. Open to everyone, signed in or not. Each
# nation's flyer links here with ?country=XX&ref=flyer.
class AmbassadorsController < ApplicationController
  BOT_MESSAGE = "We couldn't send that just now. Please try again in a moment."

  rate_limit to: 8, within: 10.minutes, only: :create, name: "ambassadors", store: RateLimitStore.store,
             by: -> { request.remote_ip },
             with: -> { redirect_to ambassadors_path, alert: "That's a lot of tries. Please wait a few minutes and try again." }
  before_action :reject_bots!, only: :create

  def new
    country = params[:country].to_s.upcase
    @application = AmbassadorApplication.new(
      country: AmbassadorApplication::COUNTRIES.key?(country) ? country : nil,
      source: params[:ref].to_s.first(60).presence,
      name: current_user&.display_name, email: current_user&.email
    )
  end

  def create
    @application = AmbassadorApplication.new(application_params.merge(user: current_user))
    if @application.save
      redirect_to thanks_ambassadors_path
    else
      render :new, status: :unprocessable_entity
    end
  end

  def thanks; end

  private

  def application_params
    params.expect(ambassador_application: [ :name, :email, :phone, :country, :city, :message, :source, { reach: [] } ])
  end

  def reject_bots!
    reason = SignupGuard.bot_reason(params, remote_ip: request.remote_ip, turnstile: false)
    return unless reason

    SignupGuard.record_block!(reason, where: "ambassadors", remote_ip: request.remote_ip, email: params.dig(:ambassador_application, :email))
    redirect_to ambassadors_path, alert: BOT_MESSAGE
  end
end
