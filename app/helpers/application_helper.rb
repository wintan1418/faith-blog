# frozen_string_literal: true

module ApplicationHelper
  # The author of an anonymous breath stays anonymous in its comments too.
  # True when this comment was written by that hidden author and the viewer
  # must see "Anonymous": everyone except the author themself and the one
  # role allowed to unmask. Every view that prints a commenter's name, photo
  # or @handle has to ask this first.
  def comment_author_masked?(comment, post)
    return false unless post&.anonymous? && comment.user_id == post.user_id

    !(user_signed_in? && (current_user.id == comment.user_id || current_user.can_unmask_anonymous?))
  end

  # A tag as a hashtag. Hashtags can't hold spaces, so "remote ai work" shows
  # as #RemoteAiWork; the link still searches for the tag as stored.
  def hashtag_label(tag)
    name = tag.name.to_s
    return "##{name}" unless name.include?(" ")

    "##{name.gsub(/[^\p{Alnum}\s]/, '').split.map(&:capitalize).join}"
  end

  # An outside link to use as an href: only https:// addresses, otherwise none.
  def https_href(url)
    url.to_s if url.to_s.match?(%r{\Ahttps://[^\s]+\z}i)
  end

  # Where people reach us about privacy, accounts and safety (privacy policy, terms).
  def support_email
    ENV.fetch("SUPPORT_EMAIL", "support@brethreign.com")
  end

  include Pagy::Frontend

  # The public feed for signed-out visitors. On the web "/" is the welcome page,
  # so the feed lives at "/?browse=1"; the apps still open "/" straight into it.
  def guest_feed_path
    hotwire_native_app? ? root_path : root_path(browse: 1)
  end

  # Signed-out web visitors can read the page they landed on, but clicking
  # further asks them to join (guest_gate_controller.js). Never in the apps.
  def guest_gate?
    !user_signed_in? && !hotwire_native_app?
  end

  # Pages people share (a breath, a profile, a Page, a series) keep a join
  # bar at the bottom for signed-out visitors on phones.
  GUEST_JOIN_BAR_PAGES = %w[posts#show users#show org_pages#show series#show].freeze

  def guest_join_bar?
    guest_gate? && GUEST_JOIN_BAR_PAGES.include?("#{controller_name}##{action_name}")
  end

  def page_title(title = nil)
    base_title = "Brethreign"
    title.present? ? "#{title} - #{base_title}" : base_title
  end

  # Deterministic muted background + readable foreground for avatar fallbacks
  # without a photo. Same username → same hue every time. Sets CSS vars
  # (rather than background directly) because the base .fc-avatar rule uses
  # !important to lock the mint default — the !important rule reads these
  # vars so per-user inline values win.
  def avatar_tint_style(seed)
    return "" if seed.blank?
    hue = seed.to_s.bytes.sum % 360
    "--fc-avatar-bg: hsl(#{hue} 42% 72%); --fc-avatar-fg: hsl(#{hue} 55% 18%);"
  end

  # Whether the signed-in user has joined a post's prayer chain. The set of
  # post ids the user interceded on is loaded once per request and memoized, so
  # rendering a feed of prayer cards is a single query instead of one per card.
  # Viewer state for the card buttons, fetched once per request instead of an
  # EXISTS query per card.
  def bookmarked_post?(post)
    return false unless user_signed_in?

    @bookmarked_post_ids ||= current_user.bookmarks.pluck(:post_id).to_set
    @bookmarked_post_ids.include?(post.id)
  end

  def reshared_post?(post)
    return false unless user_signed_in?

    @reshared_post_ids ||= current_user.reshares.pluck(:post_id).to_set
    @reshared_post_ids.include?(post.id)
  end

  def joined_prayer_chain?(post)
    return false unless user_signed_in?

    @joined_prayer_post_ids ||= current_user.prayer_intercessions.pluck(:post_id).to_set
    @joined_prayer_post_ids.include?(post.id)
  end

  def preview_for(reviewable)
    case reviewable
    when Post
      [ reviewable.title, reviewable.content.to_plain_text ].compact.join(" — ")
    when Comment
      reviewable.content.to_plain_text
    else
      reviewable.try(:body).to_s
    end
  end

  def safe_external_url(url)
    uri = URI.parse(url.to_s)
    return url if uri.is_a?(URI::HTTP) || uri.is_a?(URI::HTTPS)

    "#"
  rescue URI::InvalidURIError
    "#"
  end

  def avatar_for(user, size: :medium)
    sizes = {
      small: "w-8 h-8",
      medium: "w-10 h-10",
      large: "w-16 h-16",
      xlarge: "w-24 h-24"
    }

    css_class = "#{sizes[size]} rounded-full object-cover"

    if user.profile.avatar.attached?
      variant = case size
      when :small then user.profile.avatar_thumbnail
      when :large, :xlarge then user.profile.avatar_large
      else user.profile.avatar_medium
      end
      image_tag variant, class: css_class, loading: "lazy", decoding: "async"
    else
      content_tag :div, class: "#{sizes[size]} rounded-full bg-gradient-to-br from-amber-400 to-orange-500 flex items-center justify-center text-white font-medium" do
        user.username[0].upcase
      end
    end
  end

  def time_ago_short(time)
    return "" unless time

    seconds = (Time.current - time).to_i

    case seconds
    when 0..59 then "#{seconds}s"
    when 60..3599 then "#{seconds / 60}m"
    when 3600..86399 then "#{seconds / 3600}h"
    when 86400..604799 then "#{seconds / 86400}d"
    when 604800..2419199 then "#{seconds / 604800}w"
    else time.strftime("%b %d")
    end
  end

  def pagy_nav(pagy)
    return "" if pagy.pages <= 1

    html = '<nav class="flex items-center justify-center gap-1" aria-label="Pagination">'

    if pagy.prev
      html += link_to(pagy_url_for(pagy, pagy.prev), class: "px-3 py-2 rounded-lg text-sm font-medium text-stone-600 hover:bg-stone-100 transition-colors") do
        '<svg class="w-5 h-5" fill="none" stroke="currentColor" viewBox="0 0 24 24"><path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M15 19l-7-7 7-7"/></svg>'.html_safe
      end
    end

    pagy.series.each do |item|
      case item
      when Integer
        html += link_to(item.to_s, pagy_url_for(pagy, item), class: "px-3 py-2 rounded-lg text-sm font-medium #{item == pagy.page ? 'bg-amber-100 text-amber-800' : 'text-stone-600 hover:bg-stone-100'} transition-colors")
      when String
        html += content_tag(:span, item, class: "px-3 py-2 rounded-lg text-sm font-medium bg-amber-100 text-amber-800")
      when :gap
        html += content_tag(:span, "...", class: "px-2 py-2 text-stone-400")
      end
    end

    if pagy.next
      html += link_to(pagy_url_for(pagy, pagy.next), class: "px-3 py-2 rounded-lg text-sm font-medium text-stone-600 hover:bg-stone-100 transition-colors") do
        '<svg class="w-5 h-5" fill="none" stroke="currentColor" viewBox="0 0 24 24"><path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M9 5l7 7-7 7"/></svg>'.html_safe
      end
    end

    html += "</nav>"
    html.html_safe
  end

  # Title for the apps' native top bar: the page title without the " - Brethreign" suffix,
  # or content_for(:app_title) when a page wants something different in the app.
  # content_for(:title) is already escaped, so the piece we keep stays html_safe
  # (splitting it as a plain String would escape "&#39;" a second time).
  def native_app_title
    return content_for(:app_title) if content_for?(:app_title)

    title = content_for(:title).to_s.split(/\s[-·—|]\s/).first
    title.present? ? title.html_safe : "Brethreign" # rubocop:disable Rails/OutputSafety
  end

  # App builds with native Google sign-in add "NativeGoogleSignIn" to their user agent.
  def native_google_sign_in_supported?
    request.user_agent.to_s.include?("NativeGoogleSignIn")
  end

  # iPhone app builds with Sign in with Apple add "NativeAppleSignIn" to their user agent.
  def native_apple_sign_in_supported?
    request.user_agent.to_s.include?("NativeAppleSignIn")
  end

  # The Android app's version from its user agent ("Brethreign/1.0.7; …"); 1.0.0 sent none.
  def android_app_version
    return unless hotwire_native_app? && request.user_agent.to_s.include?("Android")

    Gem::Version.new(request.user_agent.to_s[%r{Brethreign/(\d+(?:\.\d+)*)}, 1] || "1.0.0")
  end

  # The Android release settings from Admin → App versions (nil if the table isn't there yet).
  def android_release
    return @android_release if defined?(@android_release)

    @android_release = AppRelease.find_by(platform: "android")
  rescue ActiveRecord::ActiveRecordError
    @android_release = nil
  end

  # Newest version on Google Play: set on Admin → App versions (ANDROID_LATEST_VERSION is the old fallback).
  def android_latest_version
    android_release&.latest || Gem::Version.new(ENV.fetch("ANDROID_LATEST_VERSION", "1.0.1"))
  rescue ArgumentError
    nil
  end

  def android_update_available?
    version = android_app_version
    latest = android_latest_version
    version.present? && latest.present? && version < latest
  end

  # Older than the minimum set by an admin: the app shows "Update required" instead of the page.
  def android_update_required?
    version = android_app_version
    minimum = android_release&.minimum
    version.present? && minimum.present? && version < minimum
  end

  # Banner inside the app when Play has a newer version. "Not now" hides it for a week.
  # One banner at a time above every page, most pressing first: an app update,
  # then verifying the email. The feed holds its own notices back while one shows.
  def top_banner
    @top_banner ||=
      if outdated_android_app? then :android_update
      elsif outdated_ios_app? then :ios_update
      elsif show_verify_email_banner? then :verify_email
      else :none
      end
  end

  def top_banner? = top_banner != :none

  def outdated_android_app?
    android_update_available? && !current_user&.card_dismissed?(android_update_card_key)
  end

  def android_update_card_key = "app-update-#{android_latest_version.to_s.tr('.', '-')}-w#{Date.current.cweek}"

  # The iPhone/iPad app's version from its user agent ("Brethreign/1.0.11; …").
  def ios_app_version
    ua = request.user_agent.to_s
    return unless hotwire_native_app? && ua.match?(/iPhone|iPad|iOS/) && !ua.include?("Android")

    version = ua[%r{Brethreign/(\d+(?:\.\d+)*)}, 1]
    version && Gem::Version.new(version)
  end

  # Newest version on the App Store, from Admin → App versions.
  def ios_latest_version
    return @ios_latest_version if defined?(@ios_latest_version)

    @ios_latest_version = AppRelease.find_by(platform: "ios")&.latest
  rescue ActiveRecord::ActiveRecordError, ArgumentError
    @ios_latest_version = nil
  end

  def ios_update_available?
    version = ios_app_version
    latest = ios_latest_version
    version.present? && latest.present? && version < latest
  end

  def ios_update_card_key = "ios-update-#{ios_latest_version.to_s.tr('.', '-')}-w#{Date.current.cweek}"

  def outdated_ios_app?
    ios_update_available? && !current_user&.card_dismissed?(ios_update_card_key)
  end

  def ios_store_url
    app_store_url(:ios) || "https://apps.apple.com/app/brethreign"
  end

  def android_store_url
    "https://play.google.com/store/apps/details?id=com.brethreign.app"
  end

  # Store links switch the "Coming soon" badges to Download once the env var is set
  # (IOS_STORE_URL / ANDROID_STORE_URL on Hatchbox).
  # Both apps are live: the env can override a link, but never hides one.
  def app_store_url(platform)
    ENV[platform == :ios ? "IOS_STORE_URL" : "ANDROID_STORE_URL"].presence ||
      (platform == :ios ? AppDownloadsController::APP_STORE : AppDownloadsController::PLAY)
  end

  # Safari's Smart App Banner, only once the App Store link is set.
  def ios_app_id
    app_store_url(:ios).to_s[/id(\d+)/, 1]
  end
end
