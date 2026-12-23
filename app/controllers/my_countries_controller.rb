# frozen_string_literal: true

# The feed card "Are you in 🇺🇸 the United States?": Yes / Change (another
# country) / Not now. Nothing is saved or shown until the member answers.
class MyCountriesController < ApplicationController
  before_action :authenticate_user!

  HIDE_FOR = 30.days

  def update
    code = params[:country].to_s.upcase
    return head(:unprocessable_entity) unless CountryNames.valid?(code)

    profile = current_user.profile || current_user.build_profile
    # A city already says the country; the city wins there.
    profile.country_code = code unless profile.city_id
    profile.country_prompt_hidden_until = nil
    profile.skip_city_change_limit = true
    profile.save!
    BrethrenSuggestions.expire(current_user.id)
    Rails.cache.delete("people/country_chips/v1")
    respond(:confirmed, profile)
  end

  def later
    profile = current_user.profile || current_user.build_profile
    profile.update!(country_prompt_hidden_until: HIDE_FOR.from_now)
    respond(:later, profile)
  end

  def undo_later
    profile = current_user.profile
    profile&.update!(country_prompt_hidden_until: nil)
    respond(:asking, profile)
  end

  private

  def respond(state, profile)
    respond_to do |format|
      format.turbo_stream do
        render turbo_stream: turbo_stream.replace("country-prompt", partial: "feed/country_prompt",
                                                                    locals: { state: state, profile: profile, guess: params[:guess].presence || profile&.country_code })
      end
      format.html { redirect_back fallback_location: feed_path }
    end
  end
end
