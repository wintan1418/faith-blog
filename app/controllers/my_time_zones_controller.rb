# frozen_string_literal: true

# The device reports its time zone (browser Intl, also inside the apps). We
# save it only when it changed and the member hasn't fixed one by hand.
class MyTimeZonesController < ApplicationController
  before_action :authenticate_user!

  def update
    name = params[:time_zone].to_s
    return head(:unprocessable_entity) unless LocalZone.valid?(name)

    current_user.report_time_zone!(name)
    head :no_content
  end
end
