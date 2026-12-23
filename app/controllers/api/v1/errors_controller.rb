# frozen_string_literal: true

# Any /api path that doesn't exist answers in JSON, not the HTML 404 page.
class Api::V1::ErrorsController < Api::V1::BaseController
  skip_before_action :authenticate_token!

  def not_found
    render_error(:not_found, "There's nothing at #{request.request_method} #{request.path}. See brethreign.com/developers for the endpoints.")
  end
end
