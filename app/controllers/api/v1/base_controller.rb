# frozen_string_literal: true

# The posting API (/api/v1): JSON only, no cookies or sessions. Every call
# carries a personal API token (Settings > API), either as
# `Authorization: Bearer brk_...` or as an `X-Brethreign-Token` header.
# Docs: /developers.
class Api::V1::BaseController < ActionController::API
  before_action :authenticate_token!

  rescue_from ActionController::ParameterMissing, ActionDispatch::Http::Parameters::ParseError do |error|
    render_error(:bad_request, "The request body couldn't be read: #{error.message.first(120)}")
  end

  private

  attr_reader :api_token

  def current_api_user = api_token.user

  def authenticate_token!
    @api_token = ApiToken.authenticate(presented_token)
    return render_error(:unauthorized, "Missing or invalid API token. Make one in Settings > API.") unless @api_token

    @api_token.touch_used!
  end

  def presented_token
    header = request.authorization.to_s
    return header.delete_prefix("Bearer ").strip if header.start_with?("Bearer ")

    request.headers["X-Brethreign-Token"].to_s
  end

  def require_scope!(scope)
    render_error(:forbidden, "This token can't do that (it needs #{scope}).") unless api_token.can?(scope)
  end

  def render_error(status, message, details: nil)
    body = { error: message }
    body[:details] = details if details.present?
    render json: body, status: status
  end
end
