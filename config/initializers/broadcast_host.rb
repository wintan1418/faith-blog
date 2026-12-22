# frozen_string_literal: true

# Live updates (Turbo broadcasts from jobs and model callbacks) are drawn
# outside any request, so Rails fell back to http://example.org for full URLs:
# a chat row redrawn when a message arrived showed a broken profile photo
# until the page was refreshed. The renderer takes its host from the routes'
# default_url_options, so give it the real site. (Requests still use their
# own host; mailers have their own setting.)
if Rails.env.production?
  Rails.application.routes.default_url_options = {
    host: ENV.fetch("RAILS_HOST", "brethreign.com"),
    protocol: "https"
  }
end
