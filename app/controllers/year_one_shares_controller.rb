# frozen_string_literal: true

# /year-one/:token: the page a shared Year One card links to. Anyone can open
# it, signed in or not. It shows only what the card shows (breath type,
# breaths, days in the Word and the verse), never prayers or messages, then
# invites the visitor to make their own. A signed-out visitor is credited to
# the sharer if they join (ShareReferral).
class YearOneSharesController < ApplicationController
  def show
    @owner = Wrapped.sharer(params[:token])
    raise ActiveRecord::RecordNotFound unless @owner

    @recap = YearRecap.for(@owner)
    return if user_signed_in?

    ShareReferral.capture(cookies: cookies, post: nil, ref: @owner.username, ip: request.remote_ip)
  end
end
