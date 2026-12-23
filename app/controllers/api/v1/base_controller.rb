# frozen_string_literal: true

# The posting API (/api/v1): JSON only, no cookies or sessions. Every call
# carries a personal API token (Settings > API), either as
# `Authorization: Bearer brk_...` or as an `X-Brethreign-Token` header.
# Docs: /developers.
#
# Errors are always JSON: {"error": "<what went wrong>", "code": "<status
# name>", "details": [...]} (details only when there's a list to give).
class Api::V1::BaseController < ActionController::API
  before_action :authenticate_token!

  # Order matters: rescue_from checks the last-declared handler first, so the
  # catch-all comes first and the specific ones after it.
  rescue_from StandardError do |error|
    Rails.error.report(error, handled: true, context: { api: request.path })
    render_error(:internal_server_error, "Something went wrong on our side. Try again in a moment.")
  end

  rescue_from ActiveRecord::RecordNotFound do
    render_error(:not_found, "No post with that id.")
  end

  rescue_from ActionController::ParameterMissing do |error|
    render_error(:bad_request, "#{error.param} is missing.")
  end

  rescue_from ActionDispatch::Http::Parameters::ParseError do
    render_error(:bad_request, "The body isn't valid JSON. Check the quotes and commas.")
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

  SCOPE_NAMES = { "posts:write" => "post, edit or delete", "posts:read" => "read posts" }.freeze

  def require_scope!(scope)
    return if api_token.can?(scope)

    render_error(:forbidden, "This token can't #{SCOPE_NAMES.fetch(scope, scope)}. Make a token with that access in Settings > API.")
  end

  def render_error(status, message, details: nil)
    body = { error: message, code: status.to_s }
    body[:details] = details if details.present?
    render json: body, status: status
  end
end
