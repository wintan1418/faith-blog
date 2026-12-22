# frozen_string_literal: true

# Live updates (Turbo broadcasts from jobs and model callbacks) are drawn
# outside any request, so Rails falls back to http://example.org for full URLs.
# Profile photos and other uploads use full URLs, so a chat row redrawn when a
# message arrived showed a broken picture until the page was refreshed.
# Draw them on the real site instead.
if Rails.env.production?
  Rails.application.config.to_prepare do
    ApplicationController.renderer = ApplicationController.renderer.new(
      http_host: ENV.fetch("RAILS_HOST", "brethreign.com"),
      https: true
    )
  end
end
