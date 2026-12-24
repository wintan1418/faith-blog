# frozen_string_literal: true

# The feed card "Add your city": pick a city / Not now. The city sets the
# member's local time and the place on their Brethren Card; who sees it is the
# member's city setting, unchanged here.
class MyCitiesController < ApplicationController
  before_action :authenticate_user!

  HIDE_FOR = 30.days

  def update
    profile = current_user.profile || current_user.build_profile
    picked = city_params
    city = City.find_by(id: picked[:city_id].to_s.presence)
    typed = picked[:location].to_s.strip.first(100)
    if city
      profile.city = city
    elsif typed.present?
      profile.location = typed
    end
    profile.city_prompt_hidden_until = nil
    unless profile.city && profile.save
      error = profile.errors.full_messages.to_sentence.presence || "Pick your city from the list."
      return respond(:asking, profile, error: error)
    end

    BrethrenSuggestions.expire(current_user.id)
    respond(:saved, profile)
  end

  def later
    profile = current_user.profile || current_user.build_profile
    profile.update!(city_prompt_hidden_until: HIDE_FOR.from_now)
    respond(:later, profile)
  end

  def undo_later
    profile = current_user.profile
    profile&.update!(city_prompt_hidden_until: nil)
    respond(:asking, profile)
  end

  private

  def city_params
    raw = params[:profile]
    raw.respond_to?(:permit) ? raw.permit(:city_id, :location) : {}
  end

  def respond(state, profile, error: nil)
    respond_to do |format|
      format.turbo_stream do
        render turbo_stream: turbo_stream.replace("city-prompt", partial: "feed/city_prompt",
                                                                 locals: { state: state, profile: profile, error: error })
      end
      format.html { redirect_back fallback_location: feed_path, alert: error }
    end
  end
end
