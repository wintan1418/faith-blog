source "https://rubygems.org"

# Bundle edge Rails instead: gem "rails", github: "rails/rails", branch: "main"
gem "rails", "~> 8.1.0"
# The modern asset pipeline for Rails [https://github.com/rails/propshaft]
gem "propshaft"
# Use postgresql as the database for Active Record
gem "pg", "~> 1.1"
# Use the Puma web server [https://github.com/puma/puma]
gem "puma", "~> 7.2", ">= 7.2.5" # stay on 7.x; 8 is a major upgrade to plan separately
# Bundle and transpile JavaScript [https://github.com/rails/jsbundling-rails]
gem "jsbundling-rails"
# Hotwire's SPA-like page accelerator [https://turbo.hotwired.dev]
gem "turbo-rails"
# Hotwire's modest JavaScript framework [https://stimulus.hotwired.dev]
gem "stimulus-rails"
# Bundle and process CSS [https://github.com/rails/cssbundling-rails]
gem "cssbundling-rails"
# Build JSON APIs with ease [https://github.com/rails/jbuilder]
gem "jbuilder"

# Use Active Model has_secure_password [https://guides.rubyonrails.org/active_model_basics.html#securepassword]
# gem "bcrypt", "~> 3.1.7"

# Authentication
gem "devise", "~> 5.0", ">= 5.0.4"
gem "omniauth-google-oauth2", "~> 1.2"
gem "omniauth-rails_csrf_protection", "~> 1.0"

# Rich text editing
gem "actiontext"

# Full-text search
gem "pg_search", "~> 2.3"

# Friendly URLs
gem "friendly_id", "~> 5.5"

# Pagination
gem "pagy", "~> 6.2"

# Windows does not include zoneinfo files, so bundle the tzinfo-data gem
gem "tzinfo-data", platforms: %i[ windows jruby ]

# Use the database-backed adapters for Rails.cache, Active Job, and Action Cable
gem "solid_cache"
gem "solid_queue"
gem "solid_cable"

# Reduces boot times through caching; required in config/boot.rb
gem "bootsnap", require: false

# Add HTTP asset caching/compression and X-Sendfile acceleration to Puma [https://github.com/basecamp/thruster/]
gem "thruster", require: false

# Use Active Storage variants [https://guides.rubyonrails.org/active_storage_overview.html#transforming-images]
gem "image_processing", ">= 2.0.3"
gem "ruby-vips", "~> 2.2.5" # share cards, flyers and link-preview images draw with vips directly

# Cloudinary for cloud file storage
gem "cloudinary"
# Cloudflare R2 (S3-compatible) for uploads
gem "aws-sdk-s3", require: false

# Import from LinkedIn: read the profile PDF and the data-export ZIP.
gem "pdf-reader", "~> 2.12"
gem "rubyzip", "~> 3.2", require: "zip"
gem "csv", "~> 3.3"

# The blog: articles are Markdown files in app/content/blog.
gem "kramdown", "~> 2.5"
gem "kramdown-parser-gfm", "~> 1.1"

# Web push notifications (VAPID + service worker delivery)
gem "web-push", "~> 3.0"

group :development, :test do
  # See https://guides.rubyonrails.org/debugging_rails_applications.html#debugging-with-the-debug-gem
  gem "debug", platforms: %i[ mri windows ], require: "debug/prelude"

  # Static analysis for security vulnerabilities [https://brakemanscanner.org/]
  gem "brakeman", require: false

  # Checks Gemfile.lock against known security advisories [https://github.com/rubysec/bundler-audit]
  gem "bundler-audit", require: false

  # Omakase Ruby styling [https://github.com/rails/rubocop-rails-omakase/]
  gem "rubocop-rails-omakase", require: false
end

# Environment variables from .env file
gem "dotenv-rails", groups: [ :development, :test, :production ]

group :development do
  # Use console on exceptions pages [https://github.com/rails/web-console]
  gem "web-console"
end

group :test do
  # Use system testing [https://guides.rubyonrails.org/testing.html#system-testing]
  gem "capybara"
  gem "selenium-webdriver"
end

gem "action_push_native", "~> 0.3.1"
gem "googleauth", "~> 1.14" # verifies Google ID tokens from the apps
gem "jwt", "~> 3.1" # verifies Sign in with Apple tokens from the iPhone app
gem "rqrcode", "~> 2.2" # QR codes on the digital business card
gem "rotp", "~> 6.3" # authenticator-app codes for two-step sign-in

gem "ahoy_matey", "~> 5.5"

gem "rack-attack", "~> 6.8"
