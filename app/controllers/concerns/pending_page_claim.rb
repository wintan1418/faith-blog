# frozen_string_literal: true

# A page claim link opened by someone not signed in: the link waits in their
# session through sign-up or sign-in (web or app) and brings them back to the
# claim page to confirm. The token itself never shows in the logs (the
# "token" parameter is filtered).
module PendingPageClaim
  extend ActiveSupport::Concern

  KEY = :pending_page_claim

  included do
    before_action :return_to_pending_page_claim, if: -> { session[KEY].present? && user_signed_in? }
  end

  private

  def remember_page_claim(claim)
    session[KEY] = claim.token
    store_location_for(:user, page_claim_path(token: claim.token))
  end

  # The apps open the feed after sign-up: send them back to confirm the claim.
  def return_to_pending_page_claim
    return unless request.get? && request.format.html?
    return if devise_controller? || controller_path.in?(%w[email_verifications page_claims])

    token = session.delete(KEY)
    claim = PageClaim.find_by(token: token.to_s)
    redirect_to page_claim_path(token: claim.token) if claim&.usable?
  end
end
