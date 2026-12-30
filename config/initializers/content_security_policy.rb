# frozen_string_literal: true

# Content Security Policy, in REPORT-ONLY mode: browsers enforce nothing yet,
# they send what would have been blocked to /csp-reports (CspReportsController
# logs it as "[CSP]"). Once the logs are quiet, switch
# content_security_policy_report_only to false to enforce it.
#
# Scripts are the part that matters: our own bundle, inline scripts carrying
# the page's nonce (content_security_policy_nonce), and the few hosts the app
# loads scripts from (Cloudflare Turnstile, YouTube's player API, the map's
# Leaflet, and the consented Google / Meta tags). Images, media and fetches may
# come from any https host (Cloudflare R2, Cloudinary, avatars, OpenStreetMap
# tiles, link previews), so those stay broad.
#
# See https://guides.rubyonrails.org/security.html#content-security-policy-header
Rails.application.configure do
  config.content_security_policy do |policy|
    policy.default_src :self
    policy.base_uri    :self
    policy.object_src  :none
    policy.frame_ancestors :self
    policy.script_src  :self,
                       "https://challenges.cloudflare.com",
                       "https://www.youtube.com", "https://s.ytimg.com",
                       "https://unpkg.com",
                       "https://www.googletagmanager.com", "https://www.google-analytics.com",
                       "https://googleads.g.doubleclick.net", "https://connect.facebook.net"
    # Inline style attributes are everywhere (accent colours, splash timings),
    # so styles stay open; a nonce here would switch 'unsafe-inline' off.
    policy.style_src   :self, :unsafe_inline, "https://fonts.googleapis.com", "https://unpkg.com"
    policy.font_src    :self, :data, "https://fonts.gstatic.com"
    policy.img_src     :self, :https, :data, :blob
    policy.media_src   :self, :https, :data, :blob
    # Same-origin XHR and the Action Cable socket, plus direct uploads to R2 /
    # Cloudinary and the analytics beacons.
    policy.connect_src :self, :https, :wss
    policy.frame_src   :self,
                       "https://www.youtube.com", "https://www.youtube-nocookie.com",
                       "https://open.spotify.com", "https://challenges.cloudflare.com",
                       "https://www.facebook.com", "https://td.doubleclick.net", "https://www.googletagmanager.com"
    policy.worker_src  :self, :blob
    policy.manifest_src :self
    policy.report_uri "/csp-reports"
  end

  # One nonce per session, not per request: Turbo keeps the first page's
  # policy while it swaps in later pages, so their inline scripts must carry
  # the same nonce (Rails' recommended setting). A request without a session
  # id yet gets a random one.
  config.content_security_policy_nonce_generator = lambda do |request|
    request.session.id.to_s.presence || SecureRandom.base64(16)
  end
  config.content_security_policy_nonce_directives = %w[script-src]

  config.content_security_policy_report_only = true
end
