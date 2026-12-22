# frozen_string_literal: true

# Brethreign Celebrates on member pages: which occasion this member sees,
# where its strip goes, and the data its share card is drawn from.
module CelebrationsHelper
  # Main pages that get the lighter strip (the feed has the full banner;
  # chats, settings and forms stay quiet).
  STRIP_CONTROLLERS = %w[
    around answered_prayers bookmarks circles games leaderboard notifications
    pages rooms search series users church_history blog
  ].freeze

  # The live occasion for the signed-in member that they haven't closed, or nil.
  # Never breaks a page: on any error there is simply no celebration.
  def current_celebration
    return @current_celebration if defined?(@current_celebration)

    @current_celebration = begin
      if user_signed_in?
        Celebration.current_for(current_user, country: celebration_country)
      end
    rescue StandardError => e
      Rails.logger.warn("[celebrations] #{e.class}: #{e.message}")
      nil
    end
  end

  # The member's country: their city when they've set one, else where the
  # request comes from (Cloudflare), else unknown.
  def celebration_country
    current_user&.profile&.city&.country_code.presence ||
      request.headers["CF-IPCountry"].to_s.upcase[/\A[A-Z]{2}\z/].then { |c| c unless %w[XX T1].include?(c) }
  end

  def celebration_strip_page?
    STRIP_CONTROLLERS.include?(controller_path) && action_name.in?(%w[index show])
  end

  # The gentle one-time pop-up: not while "What's new" is showing, not on
  # chats or forms, and only once per occasion.
  def celebration_popup?(celebration, release_showing:)
    return false if celebration.nil? || release_showing || hotwire_native_modal?
    return false unless controller_path == "feed" || celebration_strip_page?

    !current_user.card_dismissed?(celebration.popup_key)
  end

  # The "can we see your face?" nudge: on the feed, for members (a day old or
  # more) with no profile photo, once a month at most, and never on top of
  # "What's new", the occasion's pop-up or the app's own sheets.
  def photo_nudge_key = "photo-nudge-#{Time.current.strftime('%Y-%m')}"

  def photo_nudge?(release_showing:)
    return false unless user_signed_in? && controller_path == "feed" && action_name == "index"
    # Staff can see what members see: /feed?preview=photo-nudge
    return true if params[:preview] == "photo-nudge" && (current_user.admin? || current_user.super_admin?)
    return false if release_showing || hotwire_native_modal?
    return false if current_user.created_at > 1.day.ago || current_user.profile&.avatar&.attached?
    return false if celebration_popup?(current_celebration, release_showing: release_showing)

    !current_user.card_dismissed?(photo_nudge_key)
  end

  # "Share the news": once, a pop-up offering the member's personal Google
  # Play invite flyer. Never on top of What's new, the occasion's pop-up or
  # the photo nudge; members who can't invite by link don't get it.
  SHARE_NEWS_KEY = "share-news-android"

  def share_news_popup?(release_showing:)
    return false unless user_signed_in? && controller_path == "feed" && action_name == "index"
    return false if release_showing || hotwire_native_modal? || current_user.created_at > 1.day.ago
    return false unless current_user.can_invite_by_link?
    return false if celebration_popup?(current_celebration, release_showing: release_showing) || photo_nudge?(release_showing: release_showing)

    !current_user.card_dismissed?(SHARE_NEWS_KEY)
  end

  FOLLOW_SOCIALS_KEY = "follow-socials-2026-12"
  # Members who joined before this see the "Follow us" pop-up once. People who
  # join later don't: their first days already have enough to do.
  FOLLOW_SOCIALS_BEFORE = Time.utc(2026, 12, 22, 12)

  # Once, asks existing members to follow Brethreign on Facebook and Instagram.
  # Comes after What's new and an occasion's pop-up, before the other nudges.
  def follow_socials_popup?(release_showing:)
    return false unless user_signed_in? && controller_path == "feed" && action_name == "index"
    return true if params[:preview] == "follow" && (current_user.admin? || current_user.super_admin?)
    return false if release_showing || hotwire_native_modal?
    return false unless current_user.created_at < FOLLOW_SOCIALS_BEFORE
    return false if celebration_popup?(current_celebration, release_showing: release_showing)

    !current_user.card_dismissed?(FOLLOW_SOCIALS_KEY)
  end

  STORY_ASK_KEY = "story-ask-2026-12"

  # Once, asks a settled-in member to share what Brethreign means to them.
  def story_ask_popup?(release_showing:)
    return false unless user_signed_in? && controller_path == "feed" && action_name == "index"
    return true if params[:preview] == "story" && (current_user.admin? || current_user.super_admin?)
    return false if release_showing || hotwire_native_modal? || current_user.created_at > 7.days.ago
    return false unless current_user.can_invite_by_link? && current_user.testimonial.nil?
    return false if celebration_popup?(current_celebration, release_showing: release_showing) ||
                    photo_nudge?(release_showing: release_showing) || share_news_popup?(release_showing: release_showing)

    !current_user.card_dismissed?(STORY_ASK_KEY)
  end

  def invite_flyer_card(user)
    { name: user.display_name, username: user.username, link: join_invite_url(user.username) }
  end

  def celebration_style(celebration)
    "--cel-accent: #{celebration.accent_color};"
  end

  def celebration_art_url(celebration)
    celebration.artwork.attached? ? photo_src(celebration.artwork, width: 1200) : nil
  rescue StandardError
    nil
  end

  # What the share card (share/celebration_card.js) draws.
  def celebration_card_data(celebration)
    {
      id: celebration.id,
      title: celebration.greeting_title,
      message: celebration.message,
      verse: celebration.scripture_text,
      reference: celebration.scripture_reference,
      accent: celebration.accent_color,
      emblem: celebration.emblem,
      effect: celebration.effect,
      username: current_user&.username,
      link: root_url,
      art: celebration.artwork.attached? ? { url: nil, fallback: rails_storage_proxy_path(celebration.artwork) } : nil,
      share_text: celebration.friend_message(root_url)
    }.to_json
  rescue StandardError
    {}.to_json
  end

  private

  # A native modal screen (a form presented by the app) never gets the pop-up.
  def hotwire_native_modal?
    hotwire_native_app? && request.path.end_with?("/new", "/edit")
  end
end
