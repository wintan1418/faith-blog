# frozen_string_literal: true

class Settings::ProfilesController < ApplicationController
  before_action :authenticate_user!

  def edit
    @profile = current_user.profile
  end

  def update
    @profile = current_user.profile

    if @profile.update(profile_params)
      after_save_redirect
    else
      keep_valid_photo
      render :edit, status: :unprocessable_entity
    end
  end

  private

  # "Show me" was turned on with no city: everything else saved, so come back
  # to the form, where a note by the switch says what to do.
  def after_save_redirect
    if @profile.nearby_held_back?
      flash[:nearby_needs_city] = true
      redirect_to edit_settings_profile_path, notice: "Profile saved."
    else
      recede_or_redirect_to user_path(current_user.username), notice: "Profile updated successfully!"
    end
  end

  # Another field failing must not cost the member a good photo. An unsaved
  # photo has no URL to show again, so a valid one is saved on its own (on a
  # fresh copy of the profile, so the failed fields stay as typed and
  # moderation runs as for any new photo). A refused one is dropped and the
  # error says why.
  def keep_valid_photo
    return unless @profile.attachment_changes.key?("avatar")

    photo_ok = @profile.errors[:avatar].empty?
    forget_unsaved_avatar
    @photo_saved = photo_ok && Profile.find(@profile.id).avatar.attach(profile_params[:avatar]).present?
  end

  # A refused photo (too big, wrong type) is never stored, so it has no URL:
  # showing it again would crash the page. Put the saved photo back.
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
