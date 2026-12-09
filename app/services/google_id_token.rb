# frozen_string_literal: true

# Verifies a Google ID token (the mobile apps' native Google sign-in).
#
# googleauth fetches Google's signing keys and caches them per process. If that
# fetch fails (a reset connection, a timeout), the library keeps an empty key set
# and refuses to fetch again for an hour, so every sign-in in that hour fails.
# On a network failure, or a "no matching key" failure, we drop the cached key
# sources and try again, so one blip with Google never locks sign-in out.
module GoogleIdToken
  NETWORK_ERRORS = [
    Errno::ECONNRESET, Errno::ECONNREFUSED, Errno::ETIMEDOUT, Errno::EHOSTUNREACH,
    Net::OpenTimeout, Net::ReadTimeout, OpenSSL::SSL::SSLError, SocketError, EOFError,
    Google::Auth::IDTokens::KeySourceError
  ].freeze

  # Verification failures that a fresh key set can't fix.
  FINAL_ERRORS = [
    Google::Auth::IDTokens::ExpiredTokenError, Google::Auth::IDTokens::AudienceMismatchError,
    Google::Auth::IDTokens::IssuerMismatchError, Google::Auth::IDTokens::AuthorizedPartyMismatchError
  ].freeze

  ATTEMPTS = 3

  # Raised when Google couldn't be reached after retrying.
  class Unavailable < StandardError; end

  module_function

  def verify(token, aud:)
    attempt = 0
    stale_keys_retried = false
    begin
      attempt += 1
      Google::Auth::IDTokens.verify_oidc(token, aud: aud)
    rescue *FINAL_ERRORS
      raise
    rescue Google::Auth::IDTokens::VerificationError
      # Possibly verified against an empty or outdated key set: refresh once.
      raise if stale_keys_retried
      stale_keys_retried = true
      Google::Auth::IDTokens.forget_sources!
      retry
    rescue *NETWORK_ERRORS => e
      Google::Auth::IDTokens.forget_sources!
      if attempt < ATTEMPTS
        sleep(0.25 * attempt) unless Rails.env.test?
        retry
      end
      Rails.logger.warn("[GoogleIdToken] couldn't reach Google after #{attempt} tries: #{e.class}: #{e.message}")
      raise Unavailable, e.message
    end
  end
end
