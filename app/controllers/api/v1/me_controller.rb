# frozen_string_literal: true

# GET /api/v1/me: who the token posts as, and the pages it can post as.
# A quick way to check a token works. Members have no separate display name,
# so `name` is the username; `headline` is their profile line, if any.
class Api::V1::MeController < Api::V1::BaseController
  def show
    user = current_api_user
    render json: {
      user: { username: user.username, name: user.display_name, headline: user.profile&.headline.presence,
              url: user_url(user.username) },
      token: { name: api_token.name, posts_as: api_token.page&.handle, access: api_token.read_only? ? "read" : "manage",
               scopes: api_token.scopes.to_s.split },
      pages: user.postable_pages.map { |page| { handle: page.handle, name: page.name } }
    }
  end
end
