# frozen_string_literal: true

# Google sign-in for the mobile apps. Google blocks its web sign-in inside app
# web views, so the app signs in with the phone's native Google account picker
# and posts the resulting ID token here (from inside the web view, so the
# session cookie lands where the app needs it).
class Users::NativeGoogleSessionsController < ApplicationController
  include SignInChecks

  rate_limit to: 20, within: 5.minutes, only: :create, store: AuthThrottleStore.store,
             with: -> { refuse(AuthRateLimiting::TOO_MANY_MESSAGE, :too_many_requests) }

  # The app's "Continue with Google" button points here. New app versions catch
  # this link and show the native picker; an older version that doesn't just
  # lands back on the sign-in page.
  def start
    redirect_to new_user_session_path,
                alert: "Update the Brethreign app to sign in with Google, or use your email and password."
  end

  def create
    payload = GoogleIdToken.verify(params.require(:id_token), aud: self.class.audiences)
    return refuse("Your Google email isn't verified.", :unauthorized) unless payload["email_verified"]

    user = User.from_google(google_auth(payload))
    InviteAttribution.apply!(user, cookies) if user.previously_new_record?
    unless user.active_for_authentication?
      return refuse(I18n.t("devise.failure.#{user.inactive_message}", default: "This account can't sign in."), :forbidden)
    end

    # Two-step login: the app follows "location" to the authenticator-code screen.
    if (check_path = begin_sign_in_check(user, method: "google"))
      return render json: { location: check_path }
    end

    request.env[AccountDevices::SIGN_IN_OPTIONS] = { method: user.previously_new_record? ? "signup" : "google" }
    sign_in(user, event: :authentication)
    render json: { location: after_sign_in_path_for(user) }
  rescue Google::Auth::IDTokens::VerificationError, ActionController::ParameterMissing
    refuse("Google sign in could not be completed. Please try again.", :unauthorized)
  rescue GoogleIdToken::Unavailable
    refuse("We couldn't reach Google just now. Please try again in a moment.", :service_unavailable)
  rescue ActiveRecord::RecordInvalid => e
    refuse(e.record.errors.full_messages.to_sentence, :unprocessable_entity)
  end

  # ID tokens from the apps are issued for our web client (Android) or the iOS client.
  def self.audiences
    [ ENV["GOOGLE_CLIENT_ID"], ENV["GOOGLE_IOS_CLIENT_ID"] ].compact_blank
  end

  private

  # The app always follows "location"; on failure that's the sign-in page with the reason shown.
  def refuse(message, status)
    flash[:alert] = message
    render json: { location: new_user_session_path, error: message }, status: status
  end

  def google_auth(payload)
    OmniAuth::AuthHash.new(
      provider: "google_oauth2",
      uid: payload["sub"],
      info: { email: payload["email"], name: payload["name"] }
    )
  end
end
