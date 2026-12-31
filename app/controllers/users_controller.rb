# frozen_string_literal: true

class UsersController < ApplicationController
  before_action :authenticate_user!, except: [ :show, :posts ]
  before_action :set_user, except: [ :index, :suggested, :mentions ]

  def index
    @query = params[:q].to_s.strip
    @suggestions = user_signed_in? && @query.blank? ? BrethrenSuggestions.for(current_user, limit: 12) : []
    users = User.active.includes(:profile).order(created_at: :desc)

    if @query.present?
      users = users.member_search(@query)
    end

    load_country_filter
    users = users.where(id: Profile.listed_in_country(@country).select(:user_id)) if @country

    users = users.where.not(id: current_user.id) if user_signed_in?
    users = without_blocked(users)
    load_fellow_countrymen if @country.nil? && @query.blank?
    if @country.nil? && @query.blank?
      @globe_countries = Rails.cache.fetch("people/globe_countries/v1", expires_in: 1.hour) { Profile.listed_country_codes }
    end
    # Shown once: the fellow countrymen row, then everyone else.
    if @countrymen.present?
      shown = @countrymen.map(&:id)
      users = users.where.not(id: shown)
      @suggestions = @suggestions.reject { |s| shown.include?(s.user.id) }
    end
    @packs = BrethrenPack.for_people_page if @query.blank? && @country.nil?
    @pagy, @users = pagy(users, items: 24)
  end

  # "See all" from Brethren you may know: every suggestion, as cards with Connect.
  def suggested
    @tab = BrethrenSuggestions::TABS.key?(params[:tab]) ? params[:tab] : "for-you"
    @suggestions = BrethrenSuggestions.for(current_user, limit: 48, tab: (@tab unless @tab == "for-you"))
  end

  COUNTRY_CHIPS = 4 # country chips after the viewer's own
  PROFILE_TABS = %w[breaths reels professional portfolio about].freeze

  def show
    @profile_private = !profile_visible_to_viewer?(@user)
    # Blocked either way: no breaths here (the page says so, with Unblock).
    @blocked = user_signed_in? && current_user.blocked_user_ids.include?(@user.id)
    @profile_private ||= @blocked
    @tab = PROFILE_TABS.include?(params[:tab]) ? params[:tab] : "breaths"
    @tab = "professional" if @tab == "portfolio" # Work shows both
    record_profile_view
    own = user_signed_in? && current_user == @user
    @profile_views = ProfileViews.week_summary(@user) if own && @tab == "about" # "Just for you", on your About tab
    @gentle_streak = GentleStreak.for(@user) if own && @tab == "about" # only ever your own
    @strength = ProfessionalStrength.new(@user) if @tab == "professional" && @user == current_user
    @reels = @user.reels.published.includes(poster_attachment: :blob).order(created_at: :desc).limit(60) if @tab == "reels"

    if @profile_private || @tab != "breaths"
      @items = []
      @pagy, @items = pagy_array(@items, items: 20)
      @posts = []
      return
    end

    load_profile_series
    @pagy, @items = profile_items_page
    @posts = @items.map(&:post) # back-compat for any partials still using @posts
  end

  # The profile card that pops up when you rest the mouse on someone's
  # photo or name (peek_controller.js). Nothing for private or blocked
  # profiles: the link still goes to the profile, which explains.
  PEEK_MUTUALS = 5

  def peek
    return head(:no_content) unless profile_visible_to_viewer?(@user) && !blocked_with?(@user)

    mutual_ids = @user == current_user ? [] : (current_user.connection_ids & @user.connection_ids)
    @mutual_count = mutual_ids.size
    @mutuals = User.where(id: mutual_ids.first(PEEK_MUTUALS)).includes(profile: { avatar_attachment: :blob }).to_a
    # The back of the card: what you both share (PeekShared).
    @shared = PeekShared.between(current_user, @user).items
    @connected = @user != current_user && current_user.connected_with?(@user)
    render layout: false
  end

  def posts
    # Same rule as the profile page: private, or blocked either way, shows no breaths.
    @blocked = user_signed_in? && current_user.blocked_user_ids.include?(@user.id)
    @profile_private = !profile_visible_to_viewer?(@user) || @blocked
    scope = @profile_private ? @user.posts.none : profile_posts_scope
    @pagy, @posts = pagy(scope.for_cards.recent)
    @tab = "breaths"
    @items = @posts.map { |post| FeedItem.from_post(post) }
    render :show
  end

  def mentions
    query = params[:query].to_s.strip.downcase
    suggestions = []

    # Special @everyone token — anyone can use to ping their room
    if query.empty? || "everyone".start_with?(query)
      suggestions << {
        username:   "everyone",
        name:       "Notify everyone in this room",
        avatar_url: nil,
        broadcast:  true
      }
    end

    # Super-admin only @all token — platform-wide ping
    if (current_user.respond_to?(:super_admin?) && current_user.super_admin?) &&
       (query.empty? || "all".start_with?(query))
      suggestions << {
        username:   "all",
        name:       "Notify every member of the platform",
        avatar_url: nil,
        broadcast:  true,
        platform:   true
      }
    end

    if query.length >= 1
      users = without_blocked(User.active.includes(:profile))
                  .where("username ILIKE ?", "%#{query}%")
                  .order(:username)
                  .limit(10)
      suggestions += users.map do |u|
        {
          username:   u.username,
          name:       u.display_name,
          avatar_url: u.profile&.avatar&.attached? ? url_for(u.profile.avatar) : nil
        }
      end
    end

    render json: suggestions
  end

  def follow
    # Already following (a double tap, or a stale button) is a success too.
    if current_user.follow(@user) || current_user.active_follows.exists?(following: @user)
      respond_to do |format|
        format.html { redirect_back fallback_location: user_path(@user.username), notice: "You are now following #{@user.display_name}!" }
        format.turbo_stream
      end
    else
      redirect_back fallback_location: user_path(@user.username), alert: "Unable to follow user."
    end
  end

  def unfollow
    if current_user.unfollow(@user)
      respond_to do |format|
        format.html { redirect_back fallback_location: user_path(@user.username), notice: "You unfollowed #{@user.display_name}." }
        format.turbo_stream
      end
    else
      redirect_back fallback_location: user_path(@user.username), alert: "Unable to unfollow user."
    end
  end

  def followers
    return redirect_private_profile unless profile_visible_to_viewer?(@user) && !blocked_with?(@user)

    @pagy, @users = pagy(without_blocked(@user.followers.includes(:profile)), items: 24)
  end

  def following
    return redirect_private_profile unless profile_visible_to_viewer?(@user) && !blocked_with?(@user)

    @pagy, @users = pagy(without_blocked(@user.following.includes(:profile)), items: 24)
  end

  private

  # People by country: the chips (the viewer's own country first, then the
  # biggest groups, by order only) and the country picked, if any.
  def load_country_filter
    code = params[:country].to_s.upcase
    @country = code if CountryNames.valid?(code)
    @own_country = current_user&.profile&.country_code if user_signed_in?
    biggest = Rails.cache.fetch("people/country_chips/v2", expires_in: 1.hour) do
      listed = Arel.sql("COALESCE(profiles.country_code, profiles.signin_country)")
      Profile.where.not(country_code: nil).or(Profile.where.not(signin_country: nil))
             .city_shown_to_everyone.adults_or_unknown
             .group(listed).order(Arel.sql("COUNT(*) DESC")).limit(COUNTRY_CHIPS + 1).pluck(listed)
    end
    @country_chips = ([ @own_country ] + biggest).compact.uniq.first(COUNTRY_CHIPS + 1)
    @country_chips << @country if @country && !@country_chips.include?(@country)
  end

  # "People from 🇺🇸 United States": a few fellow countrymen on /people.
  def load_fellow_countrymen
    return unless @own_country

    people = User.active.where(id: Profile.listed_in_country(@own_country).select(:user_id))
                 .where.not(id: current_user.id).includes(:profile).order(created_at: :desc)
    @countrymen = without_blocked(people).limit(6).to_a
  end

  def set_user
    # Usernames keep their capitals ("Victoria"), but links and @mentions often arrive lower-case.
    @user = User.find_by(username: params[:username]) ||
            User.where("LOWER(username) = ?", params[:username].to_s.downcase).first!
  end

  def blocked_with?(user)
    user_signed_in? && current_user.blocked_user_ids.include?(user.id)
  end

  # Members the viewer blocked (or who blocked them) leave every list.
  def without_blocked(users)
    blocked = user_signed_in? ? current_user.blocked_user_ids : []
    blocked.any? ? users.where.not(id: blocked) : users
  end

  def redirect_private_profile
    redirect_to user_path(@user.username), alert: "This profile is private."
  end

  # A private profile (public_profile = false) hides its posts from everyone
  # except the owner and admins/moderators.
  # Anonymous breaths never appear on (or count toward) their author's
  # profile — that would unmask them. The author still sees their own.
  PROFILE_PER_PAGE = 20

  # The profile's breaths and reposts, newest first, one page at a time. The
  # order and the page are worked out in SQL over ids and times only (a
  # UNION of the two), then just that page's cards are loaded. Before, the
  # page loaded 60 full post cards and 60 repost cards to show 20, and
  # nothing older than those 120 could be reached.
  def profile_items_page
    posts = profile_posts_scope.unscope(:order)
                               .select("'post' AS kind, posts.id AS item_id, COALESCE(posts.published_at, posts.created_at) AS at")
    reshares = profile_reshares_scope.unscope(:order)
                                     .select("'reshare' AS kind, reshares.id AS item_id, reshares.created_at AS at")
    items = "(#{posts.to_sql} UNION ALL #{reshares.to_sql}) AS profile_items"
    connection = Post.connection

    count = connection.select_value("SELECT COUNT(*) FROM #{items}").to_i
    page = [ params[:page].to_i, 1 ].max
    pagy = Pagy.new(count: count, page: page, items: PROFILE_PER_PAGE)
    rows = connection.select_rows("SELECT kind, item_id FROM #{items} ORDER BY at DESC, kind, item_id DESC " \
                                  "LIMIT #{pagy.items.to_i} OFFSET #{pagy.offset.to_i}")

    post_ids    = rows.filter_map { |kind, id| id.to_i if kind == "post" }
    reshare_ids = rows.filter_map { |kind, id| id.to_i if kind == "reshare" }
    cards    = post_ids.any? ? Post.for_cards.where(id: post_ids).index_by(&:id) : {}
    reshared = reshare_ids.any? ? Reshare.includes(:user, post: Post::CARD_INCLUDES).where(id: reshare_ids).index_by(&:id) : {}

    items_on_page = rows.filter_map do |kind, id|
      if kind == "post"
        cards[id.to_i] && FeedItem.from_post(cards[id.to_i])
      else
        reshared[id.to_i] && FeedItem.from_reshare(reshared[id.to_i])
      end
    end
    [ pagy, items_on_page ]
  end

  def profile_posts_scope
    # Posts written as a page belong to the page, not the writer's profile.
    scope = @user.posts.published.personal.in_rooms_visible_to(current_user)
    user_signed_in? && current_user == @user ? scope : scope.where(anonymous: false)
  end

  # Reposts on a profile: only of breaths this viewer could read on their own
  # (live, approved, in a room they may enter) and not by someone they've
  # blocked. A breath its author drafted or archived leaves every profile
  # that reposted it. Anonymous breaths are never filtered by their author.
  def profile_reshares_scope
    readable = Post.published.in_rooms_visible_to(current_user)
                   .without_blocked_authors(user_signed_in? ? current_user.blocked_user_ids : [])
    Reshare.where(user: @user).where(post_id: readable.select(:id))
  end

  # The "Series" row above the breaths: series with a part this viewer may
  # read, with how many. The member sees all of their own.
  def load_profile_series
    own = user_signed_in? && current_user == @user
    parts = own ? Post.where(user: @user) : Post.series_listable
    @series_part_counts = parts.where(series_id: @user.series.select(:id)).group(:series_id).count
    @profile_series = @user.series.where(id: @series_part_counts.keys).order(updated_at: :desc).to_a
  end

    # Who viewed your profile: real people only, once a day (ProfileViews).
    def record_profile_view
      return if impression_bot? || request.format.turbo_stream? || params[:page].present?

      ProfileViews.record!(viewed: @user, viewer: current_user, referer: request.referer, via: params[:via],
                           guest_key: (impression_viewer_key unless user_signed_in?))
    end

    def profile_visible_to_viewer?(user)
    return true if user.profile&.public_profile? != false
    return false unless user_signed_in?

    current_user == user || current_user.admin_or_moderator?
  end
end
