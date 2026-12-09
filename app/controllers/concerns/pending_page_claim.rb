# frozen_string_literal: true

# A page claim link opened by someone not signed in: the link waits in their
# session through sign-up or sign-in (web or app), email verification and
# onboarding, and brings them back to the claim page to confirm. Browsing
# elsewhere in between can't lose it: it wins over any stored return path,
# and until it's claimed (or stops working) the feed shows a "your page is
# waiting" banner. The token itself never shows in the logs (the "token"
# parameter is filtered).
module PendingPageClaim
  extend ActiveSupport::Concern

  KEY = :pending_page_claim
  # Set once we've sent a signed-in member back to the claim page, so they
  # aren't bounced there on every page after that (the feed banner remains).
  RETURNED_KEY = :pending_page_claim_returned

  included do
    before_action :return_to_pending_page_claim, if: -> { session[KEY].present? && user_signed_in? }
    helper_method :pending_page_claim
  end

  private

  def remember_page_claim(claim)
    session[KEY] = claim.token
    session.delete(RETURNED_KEY)
    store_location_for(:user, page_claim_path(token: claim.token))
  end

  def forget_page_claim
    session.delete(KEY)
    session.delete(RETURNED_KEY)
  end

  # The usable claim waiting in this session, if any (forgotten once it isn't).
  def pending_page_claim
    return @pending_page_claim if defined?(@pending_page_claim)

    token = session[KEY]
    claim = token.present? ? PageClaim.includes(:page).find_by(token: token.to_s) : nil
    forget_page_claim if token.present? && !claim&.usable?
    @pending_page_claim = claim&.usable? ? claim : nil
  end

  # Where to go after sign-up, sign-in or verifying the email: the waiting
  # claim beats anything else that was stored.
  def pending_page_claim_path
    pending_page_claim && page_claim_path(token: pending_page_claim.token)
  end

  # The first page a signed-in member loads with a claim waiting (the apps
  # open the feed after sign-up) sends them to the claim page, once.
  def return_to_pending_page_claim
    return unless request.get? && request.format.html?
    return if devise_controller? || controller_path.in?(%w[email_verifications page_claims])
    return if session[RETURNED_KEY]
    return unless (path = pending_page_claim_path)

    session[RETURNED_KEY] = true
    redirect_to path
  end
end
