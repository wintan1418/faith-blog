# frozen_string_literal: true

# /claim/<token>: a leader's private link to the page Brethreign prepared for
# them. Anyone with the link sees a preview; signing up or in brings them
# back here, and "Claim your page" makes them its owner (PageClaim#claim!).
class PageClaimsController < ApplicationController
  rate_limit to: 40, within: 10.minutes, only: :show, store: AuthThrottleStore.store,
             with: -> { render plain: "Too many tries. Please wait a few minutes.", status: :too_many_requests }
  rate_limit to: 10, within: 1.hour, only: :create, store: AuthThrottleStore.store,
             with: -> { redirect_to root_path, alert: "Too many tries. Please wait a few minutes." }

  before_action :set_claim

  def show
    return render(:unknown, status: :not_found) unless @claim

    @page = @claim.page
    @preparer_viewing = user_signed_in? && current_user.id == @claim.prepared_by_id
    @claim.mark_opened! if @claim.usable? && !@preparer_viewing && !current_user&.super_admin?
    if @claim.usable? && !@preparer_viewing
      remember_page_claim(@claim) unless user_signed_in? && session[PendingPageClaim::KEY] == @claim.token
      session[PendingPageClaim::RETURNED_KEY] = true if user_signed_in?
    elsif session[PendingPageClaim::KEY] == @claim.token
      forget_page_claim
    end
    render :show, status: (@claim.usable? || @claim.claimed? ? :ok : :gone)
  end

  def create
    return render(:unknown, status: :not_found) unless @claim
    unless user_signed_in?
      remember_page_claim(@claim)
      return redirect_to new_user_registration_path
    end

    @claim.claim!(current_user)
    forget_page_claim
    redirect_to org_page_path(@claim.page), flash: { page_claimed: true, notice: "#{@claim.page.name} is yours. Welcome!" }
  rescue PageClaim::NotClaimable => e
    redirect_to page_claim_path(token: @claim.token), alert: e.message
  end

  private

  def set_claim
    @claim = PageClaim.includes(page: [ { logo_attachment: :blob }, { cover_attachment: :blob } ]).find_by(token: params[:token].to_s)
  end
end
