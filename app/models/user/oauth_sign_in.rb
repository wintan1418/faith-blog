# frozen_string_literal: true

# Signing in with Google or Apple, and linking those to a password account.
module User::OauthSignIn
  extend ActiveSupport::Concern

  OAUTH_PROVIDER_NAMES = { "google_oauth2" => "Google", "apple" => "Apple" }.freeze

  class_methods do
    # Also used for Sign in with Apple (provider "apple").
    #
    # Emails on password sign-ups are never confirmed, so anyone could have
    # registered someone else's address first ("pre-account hijack"). When a
    # Google / Apple sign-in — which proves the person owns the address — links
    # to an existing password account for the first time, the old password is
    # replaced with a random one (which also signs out every other session) and
    # the member is emailed how to set a new one. Whoever registered the address
    # earlier can no longer get in. Linking only happens on a verified email.
    def from_google(auth)
      email = auth.info.email.to_s.downcase
      user = find_by(provider: auth.provider, uid: auth.uid)
      if user
        # The provider has just proven the address again.
        user.mark_email_verified! if email.present? && user.email.to_s.casecmp?(email) && oauth_email_verified?(auth)
        return user
      end

      user = find_by(email: email)
      return create_from_oauth!(auth, email) unless user

      unless oauth_email_verified?(auth)
        user = new(email: email)
        user.errors.add(:email, "isn't verified with #{OAUTH_PROVIDER_NAMES.fetch(auth.provider.to_s, 'your provider')}, so it can't be linked to an existing account")
        raise ActiveRecord::RecordInvalid, user
      end

      first_link = user.provider.blank?
      user.provider = auth.provider
      user.uid = auth.uid
      user.email_verified_at ||= Time.current
      if first_link || user.encrypted_password.blank?
        user.password = Devise.friendly_token.first(32)
        user.password_generated = true
        user.skip_password_change_notification!
        user.failed_attempts = 0
        user.locked_at = nil
        user.unlock_token = nil
      end
      user.save!
      AccountSecurityMailer.with(user: user, provider: auth.provider.to_s).linked_to_provider.deliver_later if first_link
      user
    end

    def create_from_oauth!(auth, email)
      user = new(email: email, username: unique_username_from(auth), password: Devise.friendly_token.first(32),
                 provider: auth.provider, uid: auth.uid, email_verified_at: Time.current)
      user.password_generated = true
      user.save!
      user
    end

    # Native Google / Apple callers verify email_verified before calling us (and
    # build an auth hash with no extra). The web Google callback carries Google's
    # own flag in extra.raw_info / extra.id_info; if a provider sends extra but no
    # flag at all, the email counts as unverified.
    def oauth_email_verified?(auth)
      extra = auth.respond_to?(:extra) ? auth.extra : nil
      return true if extra.blank?

      flag = extra.dig("raw_info", "email_verified")
      flag = extra.dig("id_info", "email_verified") if flag.nil?
      [ true, "true" ].include?(flag)
    end

    def unique_username_from(auth)
      base = auth.info.name.presence || auth.info.email.to_s.split("@").first || "brethren"
      username = base.parameterize(separator: "_").gsub(/[^a-zA-Z0-9_]/, "").presence || "brethren"
      username = username.first(24)
      candidate = username
      suffix = 2

      while exists?(username: candidate)
        candidate = "#{username.first(24)}_#{suffix}"
        suffix += 1
      end

      candidate
    end
  end

  def oauth_provider_name = OAUTH_PROVIDER_NAMES.fetch(provider.to_s, provider.to_s.titleize)
end
