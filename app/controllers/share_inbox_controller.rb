# frozen_string_literal: true

# "Share to Brethreign": another app's share sheet opens the phone app on this
# page with the photos, text or link someone shared. The phone app holds them
# (share_inbox.js reads them through its bridge), so nothing is stored here
# until the member posts it as a breath or puts it on their status.
class ShareInboxController < ApplicationController
  before_action :authenticate_user!

  def show
  end
end
