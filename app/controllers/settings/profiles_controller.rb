# frozen_string_literal: true

class Settings::ProfilesController < ApplicationController
  before_action :authenticate_user!

  def edit
    @profile = current_user.profile
  end

  def update
    @profile = current_user.profile

    if @profile.update(profile_params)
      recede_or_redirect_to user_path(current_user.username), notice: "Profile updated successfully!"
    else
      forget_unsaved_avatar
      render :edit, status: :unprocessable_entity
    end
  end

  private

  # A refused photo (too big, wrong type) is never stored, so it has no URL:
  # showing it again would crash the page. Put the saved photo back and let
  # the error message explain.
  def forget_unsaved_avatar
    return unless @profile.attachment_changes.key?("avatar")

    @profile.attachment_changes.delete("avatar")
    @profile.association(:avatar_attachment).reset
    @profile.association(:avatar_blob).reset
  end

  def profile_params
    params.expect(profile: [ :bio, :location, :faith_background, :website, :public_profile, :avatar,
                             :birth_month, :birth_day, :birth_year, :show_birthday,
                             :city_id, :show_in_nearby, :city_visibility, :country_code, :avatar_shape ]).tap do |p|
      p.delete(:city_visibility) unless Profile.city_visibilities.key?(p[:city_visibility].to_s)
      if p.key?(:country_code)
        code = p[:country_code].to_s.upcase
        CountryNames.valid?(code) || code.blank? ? p[:country_code] = code.presence : p.delete(:country_code)
      end
    end
  end
end
