# frozen_string_literal: true

# POST /impressions { ids: [...] }: the breaths a reader actually saw on the
# feed (on screen for a second; see impressions_controller.js). Each counts
# once per viewer per day (Post.record_impressions!). Members and guests both
# count; bots and authors seeing their own breaths don't. Never errors the
# page: the reply is always 204.
class ImpressionsController < ApplicationController
  skip_before_action :touch_last_seen, raise: false
  rate_limit to: 60, within: 1.minute, name: "impressions", store: RateLimitStore.store,
             by: -> { current_user&.id || request.remote_ip }, with: -> { head :too_many_requests }

  def create
    unless impression_bot?
      Post.published.record_impressions!(Array(params[:ids]), viewer_key: impression_viewer_key, skip_user_id: current_user&.id)
    end
    head :no_content
  rescue StandardError => e
    Rails.logger.warn("[impressions] #{e.class}: #{e.message}")
    head :no_content
  end
end
