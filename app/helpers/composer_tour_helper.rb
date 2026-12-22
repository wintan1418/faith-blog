# frozen_string_literal: true

# The one-time walkthrough in the composer after its redesign (Dec 2026):
# it points out where the post types, writing help and extra options went.
# Only for members who knew the old composer; shown once, remembered on the
# account. Admins can replay it with ?tour=composer.
module ComposerTourHelper
  COMPOSER_TOUR_KEY = "composer-tour-2026-12"
  COMPOSER_TOUR_BEFORE = Time.utc(2026, 12, 22, 20)

  def composer_tour?(post)
    return false unless user_signed_in? && post.new_record?
    return true if params[:tour] == "composer" && current_user.admin?
    return false unless current_user.created_at && current_user.created_at < COMPOSER_TOUR_BEFORE

    !current_user.card_dismissed?(COMPOSER_TOUR_KEY)
  end
end
