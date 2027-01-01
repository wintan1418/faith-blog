# frozen_string_literal: true

class FeedController < ApplicationController
  before_action :authenticate_user!
  # Infinite scroll (?page=N) only appends cards; it never shows the sidebar or onboarding.
  before_action :load_sidebar_context, unless: :next_page?, except: :new_posts
  before_action :load_onboarding_progress, unless: :next_page?, except: :new_posts
  # The pill's background check isn't a page view.
  skip_after_action :track_page_view, only: :new_posts
  # The rule that room posts stay in their rooms. Always on; the older feed
  # tests, which post into rooms to test other things, switch it off.
  class_attribute :rooms_stay_in_rooms, default: true

  helper_method :feed_next_page_url, :feed_fresh?, :feed_as_of, :time_param_value, :feed_filter_params

  PER_PAGE        = 20
  # Cards of page one drawn in the first paint; the rest of the page follows a
  # moment later in the same order (feed/index, feed_rest_controller.js).
  FIRST_PAINT     = 4

  def index
    load_feed_filter
    offer_interests
    unless next_page? || @category || @flair
      load_while_away
      load_country_prompt
      load_city_prompt
      load_suggestions
      load_new_brethren
      load_around_card
      load_invite_card
      load_daily_bible
      load_feedback_prompt
      load_socials_card
      load_first_breath_card
      load_wrapped_card
      # "Be the first to reply" is members' breaths: not for a mix without People.
      load_unanswered_breaths if @feed_filter.empty? || @feed_filter.include?("people")
      load_grateful_card
      load_welcome_team_invite
      load_reels_shelf
      load_gentle_streak
    end
    # Pinned breaths (admin-featured) lead the feed — a community noticeboard.
    # A category chip shows only that category, so nothing is pinned above it.
    @pinned_posts = @category || @flair ? [] : local_release_posts + feed_posts_scope.where(featured: true).recent.limit(2).to_a

    posts    = Post.published.where.not(id: @pinned_posts.map(&:id)).recent
    # #31DaysOfGrateful breaths are gathered into one card (load_grateful_card)
    # and read on /grateful, so a day's thanks doesn't push everything else down.
    posts = posts.where.not(id: GratitudeEntry.post_ids)
    reshares = Reshare.order(created_at: :desc)
    if @flair
      # A flair chip (Hiring, Win, Prayer...): only breaths with that flair,
      # from anywhere, and no reposts or Updates pieces.
      posts = posts.with_flair(@flair)
      reshares = nil
    elsif @feed_filter.any?
      # Their mix, or the chip they tapped: only posts in those categories,
      # and only reposts of such posts.
      wanted = FeedCategories.posts_scope(@feed_filter)
      posts = @news_topic ? Post.none : posts.merge(wanted)
      reshares = @news_topic ? nil : reshares.where(post_id: wanted.select(:id))
    end
    # Breaths made inside a room are read in that room: the main feed leaves
    # them out unless the member switched them on. A tapped chip still shows
    # its rooms (Faith brings the prayer room), since that is a deliberate look.
    # Prayer requests and Toons are the exceptions (Room.shown_in_feed): they
    # stay, so the family can pray and nobody misses an episode.
    if self.class.rooms_stay_in_rooms && !@category && !@flair && !current_user.rooms_in_feed?
      feed_rooms = Room.shown_in_feed.select(:id)
      posts = posts.where(room_id: nil).or(posts.where(room_id: feed_rooms))
      @rooms_today = Post.published.where.not(room_id: nil).where.not(room_id: feed_rooms)
                         .in_rooms_visible_to(current_user).where(published_at: 24.hours.ago..).count
    end
    # Posts newer than the last visit come first and get a small "New" dot.
    @feed_fresh_after = snapshot? ? param_time(:seen) : current_user.feed_seen_at
    @items = if @flair
      show_page(feed_snapshot.mix(posts, fresh_after: @feed_fresh_after))
    elsif @category
      show_page(category_pieces.merge(feed_snapshot.mix(posts, reshares: reshares, fresh_after: @feed_fresh_after)))
    else
      show_page(bot_turns.interleave(feed_snapshot.mix(posts, reshares: reshares, fresh_after: @feed_fresh_after)))
    end
    load_calm_digest unless next_page? || @category || @flair
    # They've now seen the top of the feed (written at most once a minute).
    current_user.mark_feed_seen!(feed_as_of) unless params[:page].to_i > 1
    respond_to_feed
  end

  # The "New posts" pill: how many feed posts arrived after `since` (the time
  # the page on screen was built) that this member hasn't seen, plus up to
  # three of their authors' faces. Same rules as the feed: published and
  # approved only, nobody blocked, and anonymous posts are counted but never
  # show their author (nor are they left out because of a block, which would
  # give the author away). The page asks on load, when the app comes back to
  # the front, and when a live "post arrived" marker comes in.
  def new_posts
    since = [ param_time(:since), current_user.feed_seen_at ].compact.max
    if since
      scope = Post.published.where("posts.published_at > ?", since).where.not(user_id: current_user.id)
                  .where.not(id: GratitudeEntry.post_ids) # gathered into one card, so not counted as new posts
                  .in_rooms_visible_to(current_user).without_blocked_authors(current_user.blocked_user_ids)
      @new_posts_count = scope.count
      recent_author_ids = scope.named.personal.reorder(published_at: :desc).limit(30).pluck(:user_id).uniq
      @new_posts_more_authors = recent_author_ids.size > 3 || scope.where(anonymous: true).exists?
      author_ids = recent_author_ids.first(3)
      authors = User.includes(profile: { avatar_attachment: :blob }).where(id: author_ids).index_by(&:id)
      @new_posts_authors = author_ids.filter_map { |id| authors[id] }
    else
      @new_posts_count = 0
      @new_posts_authors = []
      @new_posts_more_authors = false
    end
    render partial: "feed/new_posts_pill", formats: [ :html ],
           locals: { count: @new_posts_count, authors: @new_posts_authors, more_authors: @new_posts_more_authors }
  end

  def threads
    @items = show_page(feed_snapshot.mix(Post.published.threads_or_active.recent))
    respond_to_feed
  end

  def trending
    posts = Post.published
                .where(published_at: 7.days.ago..)
                .order(Arel.sql("(likes_count * 2 + comments_count * 3 + views_count * 0.1) DESC"))
    @items = show_page(feed_snapshot.in_order(posts))
    respond_to_feed
  end

  def following
    followed_user_ids = current_user.following.pluck(:id)

    # Anonymous breaths stay out of Following — showing one here would tell
    # you it came from someone you follow.
    # Plus posts from pages they follow. A page's post is the page speaking,
    # so following its writer alone doesn't bring it in.
    followed_page_ids = current_user.page_follows.pluck(:page_id)
    posts = Post.published.named.personal.where(user_id: followed_user_ids)
    posts = posts.or(Post.published.named.where(page_id: followed_page_ids)) if followed_page_ids.any?
    posts = posts.recent
    reshares = Reshare.where(user_id: followed_user_ids).order(created_at: :desc)
    @items = show_page(feed_snapshot.mix(posts, reshares: reshares))
    respond_to_feed
  end

  # The Updates tab: news, sports, jobs and free courses the bots brought in.
  # Kept apart from members' breaths; members choose which bots they see.
  def updates
    @updates_tab = true
    current_user.dismiss_card!("updates-intro") # they've found it; the banner can go
    @pinned_posts = []
    @bot_filter = Bots::Catalog.find(params[:bot])&.key
    @topic_filter = params[:topic] if @bot_filter && Bots::Catalog.fetch(@bot_filter).topics.key?(params[:topic])

    scope = BotItem.live.includes(:bot_source).newest
    scope = @bot_filter ? scope.where(bot: @bot_filter) : scope.where.not(bot: current_user.hidden_bots)
    scope = scope.where(topic: @topic_filter) if @topic_filter
    @pagy, @bot_items = pagy(scope, items: PER_PAGE)
    @my_bot_reactions = current_user.likes.where(likeable_type: "BotItem", likeable_id: @bot_items.map(&:id))
                                    .index_by(&:likeable_id)

    respond_to do |format|
      format.html { render :index }
      format.turbo_stream do
        params[:page].present? ? render("bot_items/paginate") : render(:index, formats: [ :html ], content_type: "text/html")
      end
    end
  end

  private

  # The getting-started list (until it's finished or hidden) and the
  # first-visit tour (once per account). A few cheap EXISTS queries, and none
  # at all once the list is done.
  def load_onboarding_progress
    @show_tour = current_user.tour_completed_at.nil?
    @first_day = FirstDayPath.for_feed(current_user)
    if @first_day
      # Work the steps out (with what's newly done) before remembering them as seen.
      @first_day.steps
      @first_day.remember_seen!
      # The first-day path asks for the same first steps, so the list waits.
      return
    end

    @onboarding, @onboarding_celebrate = OnboardingChecklist.feed_state(current_user)
  end

  # This visit's feed, cut at feed_as_of (see Feed::Snapshot).
  def feed_snapshot
    @feed_snapshot ||= Feed::Snapshot.new(viewer: current_user, as_of: feed_as_of)
  end

  # The main feed's Updates pieces, taking turns between breaths.
  def bot_turns
    Feed::BotTurns.new(viewer: current_user, filter: @feed_filter, as_of: feed_as_of)
  end

  # A tapped chip's Updates pieces, among its posts by time.
  def category_pieces
    Feed::CategoryPieces.new(filter: @feed_filter, news_topic: @news_topic, as_of: feed_as_of)
  end

  # One page of the mixed entries, loaded as full cards (only that page's 20).
  def show_page(entries)
    @pagy, page = pagy_array(entries, items: PER_PAGE)
    cards = Feed::PageCards.new(page, viewer: current_user)
    @my_bot_reactions = cards.bot_reactions
    cards.items
  end

  # The chip a member tapped (?c=news), or else the mix they saved. Empty means everything.
  # Sign-up ends here: a new member's first feed opens the picker once, asking
  # what they are interested in, so their feed starts with what they chose.
  # Covers every way in (email, Google, Apple, the apps). Members from before
  # this existed were told about the picker in What's new instead.
  INTERESTS_KEY = "feed-interests"
  INTERESTS_SINCE = Time.utc(2026, 12, 11)
  # Browser tests switch this off: the picker is a modal, and it would sit over
  # whatever they came to click (it has its own tests in InterestsAtSignupTest).
  class_attribute :offer_interests_enabled, default: true

  def offer_interests
    return unless offer_interests_enabled
    return unless action_name == "index" && request.format.html? && params[:page].blank? && params[:c].blank?
    return if current_user.created_at < INTERESTS_SINCE || current_user.feed_categories.any?
    return if current_user.card_dismissed?(INTERESTS_KEY)

    current_user.dismiss_card!(INTERESTS_KEY)
    @offer_interests = true
  end

  def load_feed_filter
    @feed_mix = current_user.feed_mix
    @category = FeedCategories.find(params[:c])
    @feed_filter = @category ? [ @category.key ] : @feed_mix
    @flair = params[:flair].to_s.presence_in(Post::FLAIR_FILTERS) unless @category
    if @category&.key == "news" && FeedCategories::NEWS_TOPICS[params[:t].to_s]
      @news_topic_key = params[:t].to_s
      @news_topic = FeedCategories::NEWS_TOPICS[@news_topic_key]
    end
  end

  # What the chip and its sub-tab add to a link (paging, the chips themselves).
  def feed_filter_params
    { c: @category&.key, t: @news_topic_key, flair: @flair }
  end

  # The moment this visit's feed was cut. Times travel in URLs as whole
  # microseconds (the database's precision), so page two cuts at exactly the
  # same instant as page one.
  def feed_as_of
    @feed_as_of ||= begin
      now = Time.zone.at(Rational(time_param_value(Time.current), 1_000_000))
      at = param_time(:as_of)
      at && at <= now ? at : now
    end
  end

  def time_param_value(time)
    (time.to_r * 1_000_000).to_i
  end

  # A later page of a visit that started earlier (infinite scroll carries the snapshot).
  def snapshot?
    params[:page].to_i > 1 && params[:as_of].present?
  end

  def param_time(key)
    value = params[key].to_i
    Time.zone.at(Rational(value, 1_000_000)) if value.positive?
  end

  # Posted since the member's last visit (not by them): gets a small "New" dot.
  def feed_fresh?(item)
    return false if item.bot?

    @feed_fresh_after.present? && item.timestamp > @feed_fresh_after && item.post.user_id != current_user.id
  end

  def feed_next_page_url
    url_for(page: @pagy.next, as_of: time_param_value(feed_as_of),
            seen: @feed_fresh_after && time_param_value(@feed_fresh_after), **feed_filter_params)
  end

  def feed_posts_scope
    Post.published.includes(Post::CARD_INCLUDES).in_rooms_visible_to(current_user)
        .without_blocked_authors(current_user.blocked_user_ids)
  end

  def respond_to_feed
    preload_feed_extras
    respond_to do |format|
      format.html { render :index }
      # Only infinite scroll (?page=N) wants the stream. A Turbo form that redirects
      # here (e.g. sign-in) also accepts streams but needs the full page.
      format.turbo_stream do
        if params[:page].present?
          render :paginate
        else
          render :index, formats: [ :html ], content_type: "text/html"
        end
      end
    end
  end

  # The best reply under each breath and the faces praying for each prayer
  # request on this page (Feed::CardExtras).
  def preload_feed_extras
    posts = Array(@items).reject(&:bot?).map(&:post) + Array(@pinned_posts)
    return if posts.empty?

    extras = Feed::CardExtras.new(posts, viewer: current_user)
    @feed_top_replies = extras.top_replies
    @feed_praying_faces = extras.praying_faces
  end

  # Only the infinite-scroll stream skips the sidebar. A full page at ?page=2 (reload,
  # Back, a shared link) still renders the sidebar, so it needs the data.
  # "Brethren you may know" row (first page only). Never let it break the feed.
  # A member still finding their people gets "Find your people" near the top
  # instead (one-tap Follow; see PeopleToFollow).
  def load_suggestions
    @people_to_follow = PeopleToFollow.for(current_user) if PeopleToFollow.wanted?(current_user)
    if @people_to_follow.present?
      @suggestions = nil
      return
    end

    @suggestions = BrethrenSuggestions.for(current_user, limit: 10)
    @suggestion_nudge = current_user.profile&.assembly.blank? && current_user.experiences.none?
  rescue StandardError => e
    Rails.logger.warn("[feed] suggestions failed: #{e.class}: #{e.message}")
    @suggestions = []
  end

  # "New brethren": members who joined this week, a little way down page one
  # (NewBrethren). Not while "Find your people" shows: one follow card is enough.
  def load_new_brethren
    @new_brethren = @people_to_follow.present? ? [] : NewBrethren.for(current_user)
  rescue StandardError => e
    Rails.logger.warn("[feed] new brethren failed: #{e.class}: #{e.message}")
    @new_brethren = []
  end

  # "N breathers live in Akure" (or "Add your city"), until closed.
  def load_around_card
    profile = current_user.profile
    return if profile.nil? || profile.minor?

    if profile.city_id.blank?
      @around_card = { kind: :add_city, key: "around-add-city" }
    else
      around = BreathersAround.new(current_user)
      preview = around.city_preview
      if preview.count.positive?
        # Faces only for members who can see (shown themselves, account a week old).
        locked_note = if !around.account_old_enough? then "You can see who they are after your first week on Brethreign."
        elsif !around.showing? then "Turn on Show me to see who they are. Seeing who's around means being seen too."
        end
        @around_card = { kind: :count, preview: preview, city: profile.city, locked_note: locked_note,
                         key: "around-#{profile.city_id}-#{preview.count}" }
      end
    end
    @around_card = nil if @around_card && current_user.card_dismissed?(@around_card[:key])
  rescue StandardError => e
    Rails.logger.warn("[feed] around card failed: #{e.class}: #{e.message}")
    @around_card = nil
  end

  # "Bring someone into the conversation", a little way down the feed: for
  # settled members (a few days in, not under 18), until closed.
  INVITE_CARD_KEY = "invite-friends"
  INVITE_CARD_AFTER = 3.days

  def load_invite_card
    @invite_card = current_user.created_at < INVITE_CARD_AFTER.ago &&
                   !current_user.card_dismissed?(INVITE_CARD_KEY) && current_user.can_invite_by_link?
  rescue StandardError => e
    Rails.logger.warn("[feed] invite card failed: #{e.class}: #{e.message}")
    @invite_card = false
  end

  # "Your 2026 on Brethreign is ready" (Wrapped.invite? decides when).
  def load_wrapped_card
    @wrapped_card = Wrapped.invite?(current_user)
  rescue StandardError => e
    Rails.logger.warn("[feed] wrapped card failed: #{e.class}: #{e.message}")
    @wrapped_card = false
  end

  # A feedback survey's pop-up (FeedbackCampaign.prompt_for decides who and when).
  def load_feedback_prompt
    @feedback_campaign = FeedbackCampaign.prompt_for(current_user)
  end

  # "Follow Brethreign on X, Instagram…": once, for members on their second
  # day and third visit or later, until closed (or seen: see socials_card_controller.js).
  SOCIALS_CARD_KEY = "follow-socials"
  SOCIALS_CARD_AFTER_VISITS = 3

  def load_socials_card
    @socials_card = current_user.created_at < 1.day.ago &&
                    !current_user.card_dismissed?(SOCIALS_CARD_KEY) &&
                    Ahoy::Visit.where(user_id: current_user.id).limit(SOCIALS_CARD_AFTER_VISITS).count >= SOCIALS_CARD_AFTER_VISITS
  rescue StandardError => e
    Rails.logger.warn("[feed] socials card failed: #{e.class}: #{e.message}")
    @socials_card = false
  end

  # "Say hello to everyone": for members who haven't posted yet, until they
  # post or close it. A one-tap way into the composer with an easy prompt.
  FIRST_BREATH_CARD_KEY = "first-breath"

  # "Are you in 🇺🇸 the United States?": for members who haven't said where
  # they live, guessed from where they usually sign in. Only a question.
  def load_country_prompt
    profile = current_user.profile
    return if profile && !profile.ask_country?

    code = SigninCountry.guess(current_user) || SigninCountry.normalize(request.headers["CF-IPCountry"])
    SigninCountry.refresh!(current_user, code)
    @country_guess = code
  rescue StandardError => e
    Rails.logger.warn("[country prompt] #{e.class}: #{e.message}")
    @country_guess = nil
  end

  # "Add your city": one ask at a time, so not beside the country card or in
  # a new member's first-day path.
  def load_city_prompt
    profile = current_user.profile
    @city_prompt = profile if profile && @country_guess.nil? && @first_day.nil? && profile.ask_city?
  end

  # "While you were away": once, on the first feed after a day or more away,
  # the real things that happened since (WinBack's personal list).
  def load_while_away
    stamp = session.delete(:away_since)
    return unless stamp

    @away_since = Time.zone.at(stamp.to_i)
    @while_away = WinBack.items_for(current_user, Time.current, since: @away_since, personal_only: true)
    @while_away = nil if @while_away.empty?
  rescue StandardError => e
    Rails.logger.warn("[while away] #{e.class}: #{e.message}")
    @while_away = nil
  end

  def load_first_breath_card
    @first_breath_card = @first_day.nil? && !current_user.card_dismissed?(FIRST_BREATH_CARD_KEY) &&
                         !current_user.posts.where(status: :published).exists?
  rescue StandardError => e
    Rails.logger.warn("[feed] first breath card failed: #{e.class}: #{e.message}")
    @first_breath_card = false
  end

  # "Be the first to reply": breaths that have waited a while with no answer.
  # The day's #31DaysOfGrateful in one card: how many gave thanks today, the
  # latest three, and whether the viewer still has today's to write. Their
  # breaths are left out of the feed itself. Never lets the feed fail.
  # A row of reel covers near the top of the feed, right under the day's verse:
  # one cover per person (their newest reel), so one busy poster can't fill it.
  # Tapping a cover plays that person's reels, then everyone else's.
  # Your rhythm: days in a row you showed up, rest days built in. Only you
  # see it, and only once there's a day to show. Never breaks the feed.
  def load_gentle_streak
    return unless current_user

    streak = GentleStreak.for(current_user)
    @gentle_streak = streak if streak.any?
  rescue StandardError => e
    Rails.logger.warn("[gentle-streak] #{e.class}: #{e.message}")
    @gentle_streak = nil
  end

  def load_reels_shelf
    latest = Reel.published.includes(poster_attachment: :blob, user: { profile: { avatar_attachment: :blob } })
                 .order(created_at: :desc).limit(80).to_a.uniq(&:user_id).first(10)
    counts = Reel.published.where(user_id: latest.map(&:user_id)).group(:user_id).count
    # People with a reel you haven't watched get a ring and come first, like Stories.
    seen = Array(session[:seen_reels])
    @reels_unseen = Reel.published.where(user_id: latest.map(&:user_id)).where.not(id: seen).distinct.pluck(:user_id).to_set
    @reels_shelf = latest.map { |reel| [ reel, counts[reel.user_id].to_i ] }
                         .sort_by.with_index { |(reel, _), i| [ @reels_unseen.include?(reel.user_id) ? 0 : 1, i ] }
  rescue StandardError => e
    Rails.logger.warn("[feed] reels shelf failed: #{e.class}: #{e.message}")
    @reels_shelf = []
  end

  def load_grateful_card
    return unless Gratitude.live?

    today = GratitudeEntry.visible.where(year: Gratitude.year, day: Gratitude.day_today)
                          .where.not(user_id: current_user.blocked_user_ids)
    @grateful_count = today.distinct.count(:user_id)
    @grateful_latest = today.newest.includes(user: { profile: { avatar_attachment: :blob } }).limit(3).to_a
    @grateful_mine = GratitudeEntry.exists?(user: current_user, year: Gratitude.year, day: Gratitude.day_today)
    @grateful_card = true
  rescue StandardError => e
    Rails.logger.warn("[feed] grateful card failed: #{e.class}: #{e.message}")
    @grateful_card = false
  end

  # A member who has never replied to anyone sees it first, as their way in.
  # The calm digest under "You're all caught up" (where the new breaths end):
  # a few loved breaths from today, so there's a natural place to stop.
  # Only worked out when that marker will show.
  def load_calm_digest
    return if params[:page].to_i > 1
    return unless @items.each_cons(2).any? { |a, b| feed_fresh?(a) && !feed_fresh?(b) }

    # Leave out the new breaths just read above the marker.
    seen_above = @items.select { |item| feed_fresh?(item) }.map { |item| item.post.id }
    @calm_digest = CalmDigest.for(current_user, exclude_ids: seen_above)
  end

  def load_unanswered_breaths
    @unanswered_breaths = UnansweredBreaths.for(current_user)
    @first_reply_nudge = @unanswered_breaths.any? && !current_user.comments.exists?
  end

  # "Join the welcome team": members with a few breaths, until they join or close it.
  WELCOME_TEAM_CARD_KEY = "welcome-team"

  def load_welcome_team_invite
    @welcome_team_invite = !current_user.welcome_team? && !current_user.super_admin? &&
                           !current_user.card_dismissed?(WELCOME_TEAM_CARD_KEY) &&
                           current_user.posts.where(status: :published)
                                       .limit(User::WELCOME_TEAM_INVITE_AFTER_BREATHS).count >= User::WELCOME_TEAM_INVITE_AFTER_BREATHS
  rescue StandardError => e
    Rails.logger.warn("[feed] welcome team card failed: #{e.class}: #{e.message}")
    @welcome_team_invite = false
  end

  # "Have you read your Bible today?" at the top of the feed. Never lets the feed fail.
  def load_daily_bible
    @bible_habit = BibleHabit.for(current_user)
    @bible_readers = BibleReadingDay.readers_on(@bible_habit.today)
  rescue StandardError => e
    Rails.logger.warn("[feed] daily bible card failed: #{e.class}: #{e.message}")
    @bible_habit = nil
  end

  def next_page?
    params[:page].to_i > 1 && request.format.turbo_stream?
  end

  # The side column (Feed::Sidebar). Only the infinite-scroll stream skips it.
  def load_sidebar_context
    sidebar = Feed::Sidebar.new(current_user)
    @prayer_room = sidebar.prayer_room
    @open_prayer_requests_count = sidebar.open_prayer_requests_count
    @open_prayer_requests = sidebar.open_prayer_requests
    @daily_verses  = sidebar.daily_verses
    @daily_breaths = sidebar.daily_breaths
    @birthdays_key = sidebar.birthdays_key
    @anniversaries_key = sidebar.anniversaries_key
    @my_anniversary_key = sidebar.my_anniversary_key
    @birthdays_today = sidebar.birthdays_today(@birthdays_key)
    @work_anniversaries = sidebar.work_anniversaries(@anniversaries_key)
    @my_work_anniversary = sidebar.my_work_anniversary(@my_anniversary_key)
    @user_reading_plan = sidebar.reading_plan
    @trending_breaths = sidebar.trending_breaths
    @who_to_brethren = sidebar.who_to_follow
    @release_announcement = sidebar.release_announcement
    @new_member_announcements = sidebar.new_member_announcements
  end

  # A breath opening at each member's own midnight (Post::LocalRelease), on
  # top of the feed once their day has come. Never breaks the feed.
  def local_release_posts
    Post::LocalRelease.open_for(current_user).includes(Post::CARD_INCLUDES).order(:release_on).limit(1).to_a
  rescue StandardError => e
    Rails.logger.warn("[feed] local release: #{e.class}: #{e.message}")
    []
  end
end
