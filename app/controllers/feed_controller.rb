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

  # How many recent posts/reposts the feed looks at (ids and times only). Wide
  # enough that a burst from one author can be spread out among other members.
  POSTS_BUFFER    = 200
  # Updates pieces a category chip looks at (News alone brings in hundreds a day).
  CATEGORY_BOTS_BUFFER = 150
  RESHARES_BUFFER = 60
  PER_PAGE        = 20
  # Cards of page one drawn in the first paint; the rest of the page follows a
  # moment later in the same order (feed/index, feed_rest_controller.js).
  FIRST_PAINT     = 4
  # Community-wide sidebar bits are the same for everyone: refresh every few minutes.
  SIDEBAR_TTL     = 5.minutes

  def index
    load_feed_filter
    offer_interests
    unless next_page? || @category || @flair
      load_while_away
      load_country_prompt
      load_city_prompt
      load_suggestions
      load_around_card
      load_invite_card
      load_daily_bible
      load_feedback_prompt
      load_socials_card
      load_first_breath_card
      # "Be the first to reply" is members' breaths: not for a mix without People.
      load_unanswered_breaths if @feed_filter.empty? || @feed_filter.include?("people")
      load_grateful_card
      load_welcome_team_invite
      load_reels_shelf
      load_gentle_streak
    end
    # Pinned breaths (admin-featured) lead the feed — a community noticeboard.
    # A category chip shows only that category, so nothing is pinned above it.
    @pinned_posts = @category || @flair ? [] : feed_posts_scope.where(featured: true).recent.limit(2).to_a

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
      paged_feed(posts: posts, fresh_after: @feed_fresh_after)
    elsif @category
      paged_feed(posts: posts, reshares: reshares, fresh_after: @feed_fresh_after, timeline_bots: category_bot_items)
    else
      paged_feed(posts: posts, reshares: reshares, fresh_after: @feed_fresh_after, bot_items: feed_bot_items)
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
    @items = paged_feed(posts: Post.published.threads_or_active.recent)
    respond_to_feed
  end

  def trending
    posts = Post.published
                .where(published_at: 7.days.ago..)
                .order(Arel.sql("(likes_count * 2 + comments_count * 3 + views_count * 0.1) DESC"))
    @items = paged_feed(posts: posts, keep_order: true)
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
    @items = paged_feed(posts: posts, reshares: reshares)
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

  # Speed: work out the page from ids and times only (tiny queries), then load full
  # cards (author, photos, likes, tags…) for just that page's 20 items. Before, all
  # 60 posts + 60 reposts were loaded with everything attached on every request.
  #
  # Every page of one visit is cut from the same snapshot: only posts up to
  # `as_of` (the time page one was built), mixed with the same seed. So paging
  # never repeats or skips a card even while new posts arrive; those wait for
  # the New posts pill. FeedMix spreads out runs from one author.
  def paged_feed(posts:, reshares: nil, keep_order: false, fresh_after: nil, bot_items: nil, timeline_bots: nil)
    # Nothing from people you've blocked (or who blocked you), nor their reposts.
    # Anonymous breaths stay: leaving one out because of a block would tell
    # the blocker who wrote it (Post.without_blocked_authors).
    if (blocked = current_user.blocked_user_ids).any?
      posts = posts.without_blocked_authors(blocked)
      reshares = reshares.where.not(user_id: blocked).where.not(post_id: Post.named.where(user_id: blocked).select(:id)) if reshares
    end
    # Nothing from private rooms the viewer isn't in.
    posts = posts.in_rooms_visible_to(current_user)
    posts = posts.where(published_at: ..feed_as_of)
    # A Page's post is the Page speaking: it takes turns as the Page, not as the member who runs it
    # (otherwise every bot Page and the official Page share one founder's turns and sink).
    # A member's breath nobody has answered in its first two days is "waiting":
    # FeedMix lifts it so it gets seen and replied to (never the viewer's own).
    waiting_since = UnansweredBreaths::WINDOW.ago
    entries = posts.limit(POSTS_BUFFER)
                   .pluck(:id, :published_at, :created_at, :user_id, :page_id, :series_id, :series_position, :comments_count)
                   .map do |id, published_at, created_at, user_id, page_id, series_id, part, comments|
                     at = published_at || created_at
                     { kind: :post, id: id, at: at, author_id: FeedMix.author_key(user_id, page_id),
                       series_id: series_id, part: part,
                       waiting: page_id.nil? && comments.zero? && user_id != current_user.id && at > waiting_since }
                   end
    if reshares
      # A repost is grouped with the author of the post it shares: that's whose words fill the card.
      # Only reposts of breaths the viewer may read (not drafted, archived, held, or in a closed room).
      entries += reshares.where(created_at: ..feed_as_of).joins(:post)
                         .merge(Post.published.in_rooms_visible_to(current_user)).limit(RESHARES_BUFFER)
                         .pluck("reshares.id", "reshares.created_at", "posts.user_id")
                         .map { |id, at, user_id| { kind: :reshare, id: id, at: at, author_id: user_id } }
    end
    entries = FeedMix.call(entries, seed: "#{current_user.id}:#{feed_as_of.to_date}",
                                    fresh_after: fresh_after, keep_order: keep_order)
    entries = interleave_bot_items(entries, bot_items) if bot_items
    # A category chip: its Updates pieces sit among the posts by time, newest
    # first (taking turns would starve a category with few posts, like Sports).
    if timeline_bots.present?
      entries = (entries + timeline_bots.map { |id, at| { kind: :bot, id: id, at: at, author_id: "bot" } })
                .sort_by { |e| -e[:at].to_f }
    end

    @pagy, page = pagy_array(entries, items: PER_PAGE)

    post_ids    = page.filter_map { |e| e[:id] if e[:kind] == :post }
    reshare_ids = page.filter_map { |e| e[:id] if e[:kind] == :reshare }
    cards     = Post.includes(feed_post_includes).where(id: post_ids).index_by(&:id)
    reshared  = Reshare.includes(:user, post: feed_post_includes).where(id: reshare_ids).index_by(&:id)
    bot_ids   = page.filter_map { |e| e[:id] if e[:kind] == :bot }
    bots      = bot_ids.any? ? BotItem.live.includes(:bot_source).where(id: bot_ids).index_by(&:id) : {}
    @my_bot_reactions = bot_ids.any? ? current_user.likes.where(likeable_type: "BotItem", likeable_id: bot_ids).index_by(&:likeable_id) : {}

    page.filter_map do |e|
      if e[:kind] == :bot
        bots[e[:id]] && FeedItem.from_bot_item(bots[e[:id]])
      elsif e[:kind] == :post
        cards[e[:id]] && FeedItem.from_post(cards[e[:id]])
      else
        reshared[e[:id]]&.post&.readable_by?(current_user) && FeedItem.from_reshare(reshared[e[:id]])
      end
    end
  end

  # Updates pieces mixed into the main feed, taking turns so it never feels like
  # one bot. Health, music and fitness lead, then work, food, tech news, tech
  # learning, a film pick and a free course. Each entry: bot (and topic), and
  # how far back it may reach.
  FEED_BOT_TURNS = [
    { bot: "health", fresh: 7.days },
    { bot: "music", fresh: 7.days },
    { bot: "fitness", fresh: 7.days },
    { bot: "work", fresh: 3.days },
    { bot: "food", fresh: 14.days },
    { bot: "news", topic: "tech", fresh: 2.days },
    { bot: "tech", fresh: 7.days },
    { bot: "screen", fresh: 30.days },
    { bot: "courses", fresh: 14.days }
  ].freeze
  # Breaths between pieces, repeating: 2, then 3, then 2, then 3…
  # Members' breaths always lead the feed.
  FEED_BOT_GAPS = [ 2, 3 ].freeze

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

  # A chip's Updates pieces as [id, published_at], newest first. Tapping a chip
  # is an explicit ask, so bots the member hid from their mix still show here.
  def category_bot_items
    bots = FeedCategories.bots_for(@feed_filter)
    return [] if bots.empty?

    scope = BotItem.live.where(bot: bots, published_at: ..feed_as_of)
    scope = scope.where(bot: "news", topic: @news_topic) if @news_topic
    scope.order(published_at: :desc, id: :desc).limit(CATEGORY_BOTS_BUFFER).pluck(:id, :published_at)
  end

  # The bots that take turns in the main feed. With a saved mix: only bots in
  # the picked categories, plus Sports and all the News when those are picked
  # (they aren't in the everyday turns).
  def feed_bot_turns
    turns = FEED_BOT_TURNS.reject { |t| current_user.hidden_bots.include?(t[:bot]) }
    return turns if @feed_filter.blank?

    wanted = FeedCategories.bots_for(@feed_filter) - current_user.hidden_bots
    turns = turns.select { |t| wanted.include?(t[:bot]) }
    turns = turns.reject { |t| t[:bot] == "news" } + [ { bot: "news", fresh: 2.days } ] if wanted.include?("news")
    turns += [ { bot: "sports", fresh: 2.days } ] if wanted.include?("sports")
    turns
  end

  # Newest first per turn, from this visit's snapshot, minus bots the member hid.
  def feed_bot_items
    turns = feed_bot_turns
    return if turns.empty?

    per_turn = POSTS_BUFFER / FEED_BOT_GAPS.min / turns.size + 1
    turns.map do |t|
      scope = BotItem.live.where(bot: t[:bot], published_at: (feed_as_of - t[:fresh])..feed_as_of)
      scope = scope.where(topic: t[:topic]) if t[:topic]
      scope.order(published_at: :desc, id: :desc).limit(per_turn).pluck(:id, :published_at)
    end
  end

  # Breaths first, then one piece after every 2 or 3 breaths, the bots taking turns.
  def interleave_bot_items(entries, bot_lists)
    queues = bot_lists.map { |list| list.map { |id, at| { kind: :bot, id: id, at: at, author_id: "bot" } } }
    return entries if queues.all?(&:empty?)

    out = []
    turn = 0
    gap_index = 0
    rest = entries.dup
    until rest.empty?
      gap = FEED_BOT_GAPS[gap_index % FEED_BOT_GAPS.size]
      slice = rest.shift(gap)
      out.concat(slice)
      break if slice.size < gap

      piece = nil
      queues.size.times do
        piece = queues[turn % queues.size].shift
        turn += 1
        break if piece
      end
      out << piece if piece
      gap_index += 1
    end
    out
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
    Post.published.includes(feed_post_includes).in_rooms_visible_to(current_user)
        .without_blocked_authors(current_user.blocked_user_ids)
  end

  def feed_post_includes
    Post::CARD_INCLUDES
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
  # request on this page: two queries for the whole page, not one per card.
  def preload_feed_extras
    posts = Array(@items).reject(&:bot?).map(&:post) + Array(@pinned_posts)
    return if posts.empty?

    with_replies = posts.select { |p| p.comments_count.to_i.positive? }.map(&:id)
    @feed_top_replies = {}
    if with_replies.any?
      best = Comment.visible_for(current_user).active.root_comments.where(post_id: with_replies)
                    .select("DISTINCT ON (comments.post_id) comments.*")
                    .reorder(Arel.sql("comments.post_id, comments.likes_count DESC, comments.created_at ASC"))
      @feed_top_replies = Comment.from(best, :comments).includes(:post, :rich_text_content, user: { profile: { avatar_attachment: :blob } })
                                 .index_by(&:post_id)
    end

    asks = posts.select(&:prayer_status_prayer_pending?).map(&:id)
    @feed_praying_faces = {}
    return if asks.empty?

    rows = PrayerIntercession.where(post_id: asks).where.not(user_id: current_user.blocked_user_ids)
                             .includes(user: { profile: { avatar_attachment: :blob } }).order(created_at: :desc)
    @feed_praying_faces = rows.group_by(&:post_id).transform_values { |list| list.first(3).map(&:user) }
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

  # Cached as ids (cheap to reload, safe across deploys) rather than whole records.
  # If the cache store is unavailable (e.g. its table is missing in production),
  # just compute the value: the feed must never fail because of caching.
  def cached_ids(key, &block)
    Rails.cache.fetch([ "feed-sidebar", key ], expires_in: SIDEBAR_TTL, &block)
  rescue StandardError => e
    Rails.logger.warn("[feed] cache unavailable (#{e.class}: #{e.message}); computing #{key} directly")
    block.call
  end

  def load_by_ids(scope, ids)
    records = scope.where(id: ids).index_by(&:id)
    ids.filter_map { |id| records[id] }
  end

  def load_sidebar_context
    @prayer_room = Room.where(id: cached_ids(:prayer_room) { Room.prayers.public_rooms.ordered.limit(1).pluck(:id) }).first
    prayer_room_ids = Room.prayers.select(:id)
    prayer_posts = Post.published.where(room_id: prayer_room_ids).recent

    @open_prayer_requests_count = cached_ids(:open_prayer_count) { prayer_posts.count }
    @open_prayer_requests = load_by_ids(Post.includes(:user, :room), cached_ids(:open_prayers) { prayer_posts.limit(3).pluck(:id) })

    @daily_verses  = load_by_ids(BibleVerse, cached_ids(:daily_verses) { BibleVerse.active.ordered.limit(20).pluck(:id) })
    @daily_breaths = load_by_ids(GoldenBreath, cached_ids(:daily_breaths) { GoldenBreath.active.ordered.limit(20).pluck(:id) })
    # Each card can be closed; it stays closed for that day (birthdays) or
    # that month (work anniversaries), then the next ones show again.
    @birthdays_key = "birthdays-#{Profile.today_for_birthdays.iso8601}"
    @anniversaries_key = "work-anniv-#{Date.current.strftime('%Y-%m')}"
    @my_anniversary_key = "my-work-anniv-#{Date.current.strftime('%Y-%m')}"
    @birthdays_today = current_user.card_dismissed?(@birthdays_key) ? [] : current_user.brethren_birthdays_today.to_a
    @work_anniversaries = current_user.card_dismissed?(@anniversaries_key) ? [] : current_user.brethren_work_anniversaries.to_a
    @my_work_anniversary = (current_user.work_anniversary unless current_user.card_dismissed?(@my_anniversary_key))
    @user_reading_plan = current_user.user_reading_plans.where(completed: false).order(updated_at: :desc).first

    trending_ids = cached_ids(:trending) do
      Post.published.where(published_at: 7.days.ago..)
          .order(Arel.sql("(likes_count * 2 + comments_count * 3 + views_count * 0.1) DESC"))
          .limit(4).pluck(:id)
    end
    @trending_breaths = load_by_ids(Post.includes(:user, :room), trending_ids)
    # The sidebar lists are shared by everyone (cached); drop blocked people
    # (never by an anonymous breath's hidden author) and closed rooms per viewer.
    blocked = current_user.blocked_user_ids
    hidden = ->(post) { (!post.anonymous? && blocked.include?(post.user_id)) || !post.room_accessible_by?(current_user) }
    @trending_breaths = @trending_breaths.reject(&hidden)
    @open_prayer_requests = @open_prayer_requests.reject(&hidden)

    following_ids = current_user.following.pluck(:id) << current_user.id
    # Named breaths only: an anonymous one mustn't make its author "active".
    active_author_ids = Post.published.named
                            .where(published_at: 30.days.ago..)
                            .where.not(user_id: following_ids + current_user.blocked_user_ids)
                            .group(:user_id)
                            .order(Arel.sql("COUNT(*) DESC"))
                            .limit(3)
                            .pluck(:user_id)
    @who_to_brethren = User.where(id: active_author_ids).includes(:profile).to_a

    # Fallback: if no recent authors among non-followed, show 3 newest
    # active members so the widget never disappears.
    if @who_to_brethren.size < 3
      need = 3 - @who_to_brethren.size
      already_ids = following_ids + @who_to_brethren.map(&:id)
      fillers = User.respond_to?(:active) ? User.active : User.all
      fillers = fillers.where.not(id: already_ids).order(created_at: :desc).limit(need).includes(:profile)
      @who_to_brethren += fillers.to_a
    end

    @release_announcement = Announcement.where(id: cached_ids(:release) { Announcement.latest_release&.id }).first
    @new_member_announcements = load_by_ids(Announcement.includes(:user),
                                            cached_ids(:new_members) { Announcement.recent_new_members(limit: 4).pluck(:id) })
  end
end
