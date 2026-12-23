# frozen_string_literal: true

class ApplicationController < ActionController::Base
  include Pagy::Backend
  include FriendlyRateLimits
  include PendingSeriesFollow
  include PendingCommunityInvite
  include PendingPageClaim

  before_action :check_device_session
  before_action :set_current_viewer
  before_action :reject_malformed_devise_params, if: :devise_controller?
  before_action :configure_permitted_parameters, if: :devise_controller?
  # (Guarded inside, not with `if: :user_signed_in?`: a skip_before_action
  # `only:` still evaluates the `if`, which would sign in during the password
  # POST before Users::SessionsController#create can ask for a sign-in check.)
  before_action :touch_last_seen
  before_action :require_supported_app_version
  after_action :track_page_view
  after_action :deliver_seeds_toast

  helper_method :current_user_admin?, :current_user_moderator?, :current_user_super_admin?

  # Stale CSRF tokens (page cached with old token, session expired, etc.)
  # used to dump the 422 backtrace at the user — which looked like a server
  # error. Send them to sign-in if they're not authenticated, otherwise
  # bounce them back to where they came from with a friendly hint.
  rescue_from ActionController::InvalidAuthenticityToken do
    if user_signed_in?
      redirect_back fallback_location: root_path,
                    alert: "That action expired — please try again."
    else
      session[:user_return_to] = request.referer if request.referer.present?
      redirect_to new_user_session_path,
                  alert: "Your session expired. Sign in again to continue."
    end
  end

  # A page that only has an HTML (or turbo-stream) view, asked for in another
  # format (bots, link checkers and API clients send Accept: application/json),
  # raised MissingTemplate: a 500. Answer 406 Not Acceptable instead. A missing
  # HTML view is a real bug, so that still raises.
  rescue_from ActionView::MissingTemplate do |error|
    raise error if request.format.html? || request.format.turbo_stream?

    head :not_acceptable
  end

  # A tampered or truncated signed id (an upload's blob id, say) is a bad
  # request, not a server error.
  rescue_from ActiveSupport::MessageVerifier::InvalidSignature do
    head :unprocessable_entity
  end

  protected

  # Saves a member's toggle row (bookmark, reshare, room join…). Two quick
  # taps can both see "not there yet" and race to insert; the second insert
  # trips the unique index. The row exists either way, which is what they
  # asked for, so that's a success rather than a 500.
  def save_toggle(record)
    record.save
  rescue ActiveRecord::RecordNotUnique
    true
  end

  # Devise reads params[:user] as a hash; user=some-string crashed inside it.
  def reject_malformed_devise_params
    value = params[resource_name]
    head :bad_request if value.present? && !value.is_a?(ActionController::Parameters)
  end

  # nested_param(:post, :content), but nil (not a TypeError, a 500) when a
  # bot or stale form sends post=some-string instead of the nested fields.
  def nested_param(*keys)
    keys.reduce(params) { |node, key| node.is_a?(ActionController::Parameters) ? node[key] : nil }
  end

  # optional_params(:user) for optional nested fields, but empty when the
  # value isn't a hash (calling permit on a string was a 500).
  def optional_params(key)
    value = params[key]
    value.is_a?(ActionController::Parameters) ? value : ActionController::Parameters.new
  end

  def configure_permitted_parameters
    devise_parameter_sanitizer.permit(:sign_up, keys: [ :username ])
    devise_parameter_sanitizer.permit(:account_update, keys: [ :username ])
  end

  def authenticate_admin!
    redirect_to root_path, alert: "Access denied." unless current_user&.super_admin? || current_user&.admin?
  end

  def authenticate_super_admin!
    redirect_to root_path, alert: "Access denied." unless current_user&.super_admin?
  end

  # Admins, plus Brethreign Team staff (User#can_use_staff_tools?).
  def authenticate_staff!
    redirect_to root_path, alert: "Access denied." unless current_user&.can_use_staff_tools?
  end

  # Admins, plus team members given this part of the console (User::STAFF_AREAS).
  def authenticate_staff_area!(area)
    redirect_to root_path, alert: "Access denied." unless current_user&.staff_area?(area)
  end

  def authenticate_moderator!
    redirect_to root_path, alert: "Access denied." unless current_user&.admin_or_moderator?
  end

  def current_user_admin?
    current_user&.super_admin? || current_user&.admin?
  end

  def current_user_moderator?
    current_user&.admin_or_moderator?
  end

  def current_user_super_admin?
    current_user&.super_admin?
  end

  def after_sign_in_path_for(resource)
    stored = stored_location_for(resource)
    # A page waiting to be claimed wins over wherever they were browsing.
    return pending_page_claim_path if pending_page_claim_path
    # The mobile apps always land on the feed; they reload every tab after sign-in.
    return feed_path if hotwire_native_app?

    stored || feed_path
  end

  def after_sign_out_path_for(_resource_or_scope)
    root_path
  end

  # Ends this browser's session when the member signed it out from another
  # device (Settings → Security). See AccountDevices.
  def check_device_session
    # Only a session that already exists: this must never run the password
    # strategy (that would sign in before the sign-in check).
    return unless warden.authenticated?(:user)
    return if AccountDevices.check(warden.user(:user), request) == :ok

    sign_out(:user)
    message = "You were signed out on this device. Please sign in again."
    if request.format.html? || request.format.turbo_stream?
      redirect_to new_user_session_path, alert: message, status: :see_other
    else
      head :unauthorized
    end
  end

  # Refresh user's last_seen_at on each authenticated request, but
  # throttle to once a minute so we don't write on every page hit.
  def set_current_viewer
    Current.user = current_user
  end

  def touch_last_seen
    return unless user_signed_in?

    record_app_version
    last = current_user.last_seen_at
    return if last.present? && last > 1.minute.ago

    # Back after a day or more: the feed shows "While you were away" once.
    session[:away_since] = last.to_i if last.present? && last < WinBack::AWAY_MIN.ago
    current_user.update_column(:last_seen_at, Time.current)
  end

  # Remember which Android app version a member uses, so Admin → App versions can show who is behind.
  def record_app_version
    version = helpers.android_app_version&.to_s
    return if version.nil? || current_user.android_app_version == version

    current_user.update_column(:android_app_version, version)
  end

  APP_VERSION_EXEMPT = %w[pages well_known configurations push_devices rails/health].freeze

  # An app older than the minimum version sees "Update required" instead of the page.
  def require_supported_app_version
    return unless request.get? && request.format.html?
    return if controller_path.in?(APP_VERSION_EXEMPT)
    return unless helpers.android_update_required?

    render "app_updates/required", layout: false
  end

  # "+5 seeds": seeds the viewer earned in this request (Seeds records them in
  # Current). A Turbo Stream response gets the toast (and any rank-up
  # celebration) appended; a redirect carries it to the next page in the flash.
  def deliver_seeds_toast
    points = Current.seeds_earned.to_i
    return unless points.positive? && user_signed_in?

    if response.media_type == "text/vnd.turbo-stream.html" && response.successful?
      fresh = User.find(current_user.id)
      response.body = response.body.to_s +
        view_context.render(partial: "seeds/toast_stream", formats: [ :html ], locals: { points: points, user: fresh })
    elsif response.redirect?
      flash[:seeds] = points
    end
  rescue StandardError => e
    Rails.logger.warn("[Seeds] toast failed: #{e.class}: #{e.message}")
  end

  # One "$view" per page someone opens, for Admin → Dashboard. Skips admin pages,
  # frames, background requests and Turbo's hover prefetches.
  def track_page_view
    return unless request.get? && request.format.html? && response.successful?
    return if controller_path.start_with?("admin/") || turbo_frame_request? || request.xhr?
    return if [ request.headers["Sec-Purpose"], request.headers["X-Sec-Purpose"], request.headers["Purpose"] ].join(" ").include?("prefetch")

    ahoy.track "$view", path: request.path, page: "#{controller_path}##{action_name}"
  rescue StandardError => e
    Rails.logger.warn("[ahoy] #{e.class}: #{e.message}")
  end

  # Who is seeing a breath, for impression counts: the member, or for a guest
  # Ahoy's cookieless visitor id (masked IP + browser), so guests count too.
  def impression_viewer_key
    return "u#{current_user.id}" if current_user

    token = (ahoy.visitor_token rescue nil).presence
    token ? "v#{token}" : "ip#{Digest::SHA256.hexdigest(request.remote_ip.to_s).first(16)}"
  end

  # A search engine or other bot, by Ahoy's own check.
  def impression_bot? = (ahoy.exclude? rescue false)
end
