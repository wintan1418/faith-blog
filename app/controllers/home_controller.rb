# frozen_string_literal: true

class HomeController < ApplicationController
  # Which welcome page signed-out web visitors get at "/": the scroll story
  # (:story), or the earlier page (:classic). Set HOME_PAGE=classic on the
  # server to go back without a code change; the earlier page also stays
  # reachable at /welcome-classic.
  class_attribute :front_door, default: (ENV["HOME_PAGE"].to_s == "classic" ? :classic : :story)

  # Signed-out web visitors get a welcome page at "/" (brand, Join, Sign in).
  # The public feed is still one tap away at "/?browse=1" ("Look around first"),
  # and the apps keep opening "/" straight into it.
  def index
    if user_signed_in?
      redirect_to feed_path
    elsif !hotwire_native_app? && params[:browse].blank?
      # Always the web page: bots and link checkers sometimes ask "/" for JSON.
      load_landing
      @public_home = true
      render((front_door == :classic ? :welcome : :preview), formats: :html, content_type: "text/html")
    else
      @rooms = Room.public_rooms.ordered.limit(8)
      @featured_rooms = @rooms.first(4)
      # Same author mix as the signed-in feed, so one busy author can't fill the guest view.
      recent = Post.published.in_rooms_visible_to(nil).recent.limit(200).pluck(:id, :published_at, :user_id, :page_id)
      entries = recent.map { |id, at, uid, page_id| { kind: :post, id: id, at: at, author_id: FeedMix.author_key(uid, page_id) } }
      ids = FeedMix.call(entries, seed: "guest:#{Date.current}").first(8).map { |e| e[:id] }
      @posts = Post.where(id: ids).includes(:user, :room, :tags).index_by(&:id).values_at(*ids).compact
      @prayer_posts = Post.published
                          .where(room_id: Room.prayers.public_rooms.select(:id))
                          .includes(:user, :room)
                          .recent
                          .limit(3)
      trending_ids = guest_trending_ids
      @trending_posts = Post.published.where(id: trending_ids).includes(:user, :room).index_by(&:id).values_at(*trending_ids).compact
      @resources = Resource.approved.featured.includes(:resource_category).recent.limit(4)
    end
  end

  # The earlier welcome page, kept for comparison. Not linked, not indexed,
  # and not shown inside the apps (they open straight into the feed).
  def classic
    return redirect_to(root_path) if hotwire_native_app?

    load_landing
    @archived_home = true
    render :welcome, formats: :html, content_type: "text/html"
  end

  private

  TRENDING_LIMIT = 4
  TRENDING_SCORE = "(likes_count * 2 + comments_count * 3 + views_count * 0.1) DESC"

  # The guest page's "Trending": scored over the last week (a month when the
  # week is quiet) instead of sorting every breath ever written, and shared by
  # all guests for 5 minutes. A cache failure just means computing it again.
  def guest_trending_ids
    cached = begin
      Rails.cache.read("home:guest_trending_ids")
    rescue StandardError
      nil
    end
    return cached if cached.is_a?(Array)

    ids = trending_ids_since(7.days.ago)
    ids = trending_ids_since(30.days.ago) if ids.size < TRENDING_LIMIT
    begin
      Rails.cache.write("home:guest_trending_ids", ids, expires_in: 5.minutes)
    rescue StandardError
      nil
    end
    ids
  end

  def trending_ids_since(since)
    Post.published.in_rooms_visible_to(nil).where(published_at: since..)
        .order(Arel.sql(TRENDING_SCORE)).limit(TRENDING_LIMIT).pluck(:id)
  end

  # The welcome page's numbers (one source, cached) and up to three members' stories.
  # What's on right now (Advent, #31DaysOfGrateful, a Live Moment): the most
  # active part of Brethreign, and the best reason to join today.
  def load_happening
    @happening = []
    if Gratitude.live?
      sharing = GratitudeEntry.where(year: Gratitude.year).distinct.count(:user_id)
      @happening << { key: "grateful", href: grateful_path, kicker: "#31DaysOfGrateful · day #{Gratitude.day_today}",
                      title: "What are you grateful for today?",
                      text: sharing.positive? ? "#{sharing} members are sharing a thank-you a day this December." : "One thank-you a day, all through December.",
                      cta: "Share yours" }
    end
    if Advent.live? && (door = Advent.door(Advent.opened_through))
      @happening << { key: "advent", href: advent_path, kicker: "Advent calendar · door #{door.day}", title: "Count down to Christmas",
                      text: "A carol and a kind act behind every door.", cta: "Open today's door" }
    end
    if (event = LiveEvent.current)
      @happening.unshift({ key: "live", href: live_event_path(event), kicker: event.live? ? "🔴 Live now" : "Coming up tonight",
                           title: event.title, text: event.tagline.presence || "Watch, check in and share the moment.", cta: event.live? ? "Join the moment" : "See what's on" })
    end
  rescue StandardError => e
    Rails.logger.warn("[welcome] happening failed: #{e.class}: #{e.message}")
    @happening = []
  end

  def load_landing
    @landing_numbers = LandingNumbers.current
    @landing_testimonials = Testimonial.for_homepage(limit: 24)
    load_happening
  rescue StandardError => e
    Rails.logger.warn("[welcome] landing data failed: #{e.class}: #{e.message}")
    @landing_numbers ||= LandingNumbers.new
    @landing_testimonials ||= []
  end
end
