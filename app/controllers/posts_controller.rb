# frozen_string_literal: true

class PostsController < ApplicationController
  include PostSeriesChoice

  before_action :authenticate_user!, except: [ :index, :show ]
  before_action :set_post, only: [ :show, :edit, :update, :destroy, :feature, :unfeature, :reactions, :inline_thread,
                                    :join_prayer_chain, :leave_prayer_chain, :mark_prayer_answered ]
  before_action :authorize_post!, only: [ :edit, :update, :destroy ]
  before_action :authorize_feature!, only: [ :feature, :unfeature ]
  before_action :enforce_rate_limit!, only: [ :create ]
  # AI helpers cost money per call.
  member_rate_limit to: 40, within: 1.hour, only: :check_gentleness, name: "gentleness", json: true
  member_rate_limit to: 40, within: 1.hour, only: :suggest_scripture, name: "suggest-scripture", json: true
  member_rate_limit to: 20, within: 1.hour, only: :brotherly, name: "brotherly", json: true
  member_rate_limit to: 120, within: 1.hour, only: :series_suggestion, name: "series-suggestion", json: true

  def index
    # There's no posts list page; the feed is where breaths are read.
    return redirect_to(feed_path) if request.format.html?

    @pagy, @posts = pagy(
      Post.published.in_rooms_visible_to(current_user).for_cards.recent
    )
  end

  def show
    # A held breath is invisible to signed-out visitors — including its own
    # author following an email deep link in a browser with no session. Route
    # them through sign-in and back here instead of dead-ending on the
    # "held for moderator review" placeholder.
    if @post.held_for_review? && !user_signed_in?
      store_location_for(:user, request.fullpath)
      return redirect_to new_user_session_path, alert: "Please sign in to view this breath."
    end

    @share_sharer = capture_share_ref
    @post.record_view!(viewer_key) unless current_user == @post.user || impression_bot?
    @new_comment = Comment.new
  end

  # "Who reacted" list for a breath, opened in the shared reactors modal.
  # Grouped by emoji, most-used first, newest reactor first within each group.
  def reactions
    unless @post.visible_to?(current_user)
      head :not_found
      return
    end

    likes = @post.likes.where.not(user_id: current_user&.blocked_user_ids.to_a)
                 .includes(user: { profile: { avatar_attachment: :blob } })
                 .order(created_at: :desc).to_a
    @total_reactions = likes.size
    @reaction_groups = likes.group_by(&:display_emoji)
                            .sort_by { |_emoji, group| -group.size }
  end

  def new
    @post = current_user.posts.build
    # Prefill from a share action. Escaped so the param can only ever
    # contribute plain text.
    if params[:prefill].present?
      # Words shared from another app (?from_share) can run longer, and keep their line breaks.
      limit = params[:from_share].present? ? 2_000 : 500
      @post.content = ERB::Util.html_escape(params[:prefill].to_s.first(limit)).gsub(/\r?\n/, "<br>")
    end

    # Game-result share: attaches a game card (rendered as its own block
    # with a play link) plus a warm, non-competitive opening line.
    if params[:share_game].present?
      share = Post.sanitize_game_share(
        "slug" => params[:share_game], "score" => params[:score],
        "total" => params[:total], "streak" => params[:streak], "secs" => params[:secs]
      )
      if share
        @post.game_share = share
        info = Post::GAME_SHARES[share["slug"]]
        @post.content = "Just finished a round of #{info[:name]} — #{share["score"]}/#{share["total"]}. " \
                        "Come play with me and hide some scripture in your heart. 🙌"
      end
    end

    # Daily Breath prompt: the prompt becomes the title, the body is theirs.
    if params[:prompt].present? && params[:prompt].to_s == DailyPrompt.today
      @post.title = params[:prompt].to_s.first(200)
    end

    # Lift a comment into a breath of its own: prefill the comment's words
    # (escaped, attributed) and embed the thread it came from so readers can
    # trace it back. The resulting post shares/reshares like any other.
    if params[:from_comment].present?
      comment = Comment.active.find_by(id: params[:from_comment])
      if comment&.moderation_approved? && comment.post.visible_to?(current_user)
        # Carry the WHOLE comment (generous safety cap only) — cutting it
        # mid-thought lost most of long comments.
        quoted = ERB::Util.html_escape(comment.content.to_plain_text.to_s.strip.first(8_000))
        @post.content = "💬 A word from @#{comment.user.username} that deserves its own breath:" \
                        "<blockquote>#{quoted}</blockquote>"
        @post.quoted_post = comment.post
      end
    end

    # "Post as Grace Chapel" from the page itself (/posts/new?as=gracechapel).
    if params[:as].present?
      @post.page = current_user.postable_pages.find { |page| page.handle.casecmp?(params[:as].to_s) }
    end

    @rooms = Room.public_rooms.ordered
    preload_quoted_post(params[:quote])
  end

  def create
    @post = current_user.posts.build(post_params)
    # Posting as a page: only one the writer helps run (the model checks too).
    @post.page_id = nil if @post.page_id && current_user.postable_pages.none? { |page| page.id == @post.page_id }
    @post.anonymous = false if @post.page_id
    sanitize_quoted_post!(@post)
    # Can't breathe into a private room you're not in.
    @post.room = nil if @post.room && !@post.room.accessible_by?(current_user)

    # The composer carries the game card through a hidden JSON field;
    # re-sanitize here — never trust the round trip.
    if nested_param(:post, :game_share).present?
      @post.game_share = Post.sanitize_game_share(params[:post][:game_share])
    end

    if scheduled_in_future?(@post)
      @post.status = :scheduled
      @post.published_at = nil
    end

    # Publish first, moderate async: the breath goes live immediately and
    # AiModerationGateJob (enqueued by the model's create callbacks) classifies
    # it in the background, retro-holding or blocking only when the AI actually
    # flags something. The feed must never depend on a background worker having
    # run — the old born-held flow left every post stuck whenever it didn't.
    @post.moderation_status = :approved
    series_error = assign_series_choice(@post)

    if series_error.nil? && @post.save
      handle_post_links
      finish_series_choice(@post)
      auto_group_into_series(@post)
      target = redirect_target_after_create(@post)
      if hotwire_native_app? && target == feed_path && composer_opened_from.nil?
        # The apps open the full-page composer (/posts/new) as a modal: close it
        # and reload the screen underneath, rather than pushing a second feed.
        refresh_or_redirect_to target, notice: flash_notice_for(@post)
      else
        redirect_to target, notice: flash_notice_for(@post)
      end
    else
      @post.errors.add(:base, series_error) if series_error
      @rooms = Room.public_rooms.ordered
      render :new, status: :unprocessable_entity
    end
  end

  def edit
    @rooms = Room.public_rooms.ordered
  end

  def update
    attrs = post_params.except(:page_id) # who a post speaks as is fixed once it's written
    uploaded    = Array(attrs[:images]).reject(&:blank?)
    removed_ids = Array(nested_param(:post, :remove_image_ids)).reject(&:blank?).map(&:to_i)

    # Editing must APPEND images, not replace the set. Assigning
    # kept-signed-ids + new uploads in one go keeps every model validation
    # (type / size / max count) and rolls back cleanly on failure.
    if uploaded.any? || removed_ids.any?
      kept = @post.images.attachments.reject { |a| removed_ids.include?(a.id) }
      attrs[:images] = kept.map { |a| a.blob.signed_id } + uploaded
    else
      attrs = attrs.except(:images)
    end

    was_live = @post.published?
    schedule_or_publish(attrs) unless was_live
    @post.assign_attributes(attrs)
    # The same gates as create, for whatever the edit changes: no moving a
    # breath into a private room you're not in, no quoting a breath you
    # can't see (or your own).
    @post.room_id = @post.room_id_was if @post.room_id_changed? && @post.room && !@post.room.accessible_by?(current_user)
    sanitize_quoted_post!(@post) if @post.quoted_post_id_changed?
    series_error = assign_series_choice(@post)

    if series_error.nil? && @post.save
      handle_post_links
      finish_series_choice(@post)
      auto_group_into_series(@post) unless was_live
      if @post.scheduled?
        redirect_to drafts_path, notice: flash_notice_for(@post)
      elsif @post.draft?
        redirect_to drafts_path, notice: "Draft saved — pick it back up under Drafts when you're ready."
      else
        redirect_to @post, notice: "Post updated successfully!"
      end
    else
      @post.errors.add(:base, series_error) if series_error
      @rooms = Room.public_rooms.ordered
      render :edit, status: :unprocessable_entity
    end
  end

  def destroy
    @post.destroy
    redirect_to feed_path, notice: "Post deleted successfully."
  end

  def feature
    @post.update(featured: true)
    ModerationLog.log_action(moderator: current_user, action: "featured_post", target: @post)
    redirect_to @post, notice: "Post has been featured."
  end

  def inline_thread
    comments = @post.comments.root_comments.active.visible_for(current_user)
                    .includes(:user, :replies, likes: :user).order(created_at: :desc).limit(3)
    render partial: "posts/inline_thread",
           locals: { post: @post, comments: comments, new_comment: Comment.new },
           layout: false
  end

  def unfeature
    @post.update(featured: false)
    ModerationLog.log_action(moderator: current_user, action: "unfeatured_post", target: @post)
    redirect_to @post, notice: "Post has been unfeatured."
  end

  def join_prayer_chain
    return redirect_back(fallback_location: post_path(@post), alert: "This isn't a prayer request.") unless @post.prayer?

    intercession = current_user.prayer_intercessions.find_or_create_once_by!(post: @post)
    if intercession.previously_new_record? && @post.user_id != current_user.id
      Notification.create(user: @post.user, actor: current_user, notifiable: @post, notification_type: :prayer_joined)
    end

    redirect_back fallback_location: post_path(@post), notice: "Praying with you."
  end

  def leave_prayer_chain
    current_user.prayer_intercessions.where(post: @post).destroy_all
    redirect_back fallback_location: post_path(@post), notice: "Removed from chain."
  end

  def mark_prayer_answered
    return redirect_back(fallback_location: post_path(@post), alert: "Only the author can do this.") unless @post.user_id == current_user.id

    @post.update!(prayer_status: :prayer_answered, prayer_answered_at: Time.current)

    intercessor_ids = @post.prayer_intercessions.where.not(user_id: current_user.id).pluck(:user_id)
    intercessor_ids.each do |uid|
      Notification.create(
        user_id: uid,
        actor: current_user,
        notifiable: @post,
        notification_type: :prayer_answered
      )
    end

    redirect_back fallback_location: post_path(@post), notice: "Marked answered. 🌟"
  end

  # Composer assistants — author-facing, never block publish.

  # "This looks like part 4 of The Gospel and Material Prosperity": the
  # composer asks as the title is typed. Only the author's own breaths and
  # series are looked at.
  def series_suggestion
    suggestion = SeriesSuggestions.for_title(current_user, params[:title].to_s.first(200),
                                             exclude_post_id: params[:post_id].presence&.to_i)
    return render(json: { ok: true, suggestion: nil }) unless suggestion

    render json: { ok: true, suggestion: {
      series_id: suggestion.series&.id, title: suggestion.title, part: suggestion.part,
      post_ids: suggestion.post_ids, parts_count: suggestion.post_ids.size + (suggestion.series ? suggestion.series.posts.count : 0)
    } }
  end

  def check_gentleness
    text = composer_text
    return render json: { ok: false, error: "Add a few words first." }, status: :unprocessable_entity if text.length < 20

    result = begin
      Ai::Composer::GentlenessCheck.call(content: text)
    rescue StandardError => e
      # Busy or unreachable AI: answer from the word filter instead of failing.
      Rails.logger.warn("[GentlenessCheck] #{e.class}: #{e.message.to_s.first(300)}")
      Ai::Composer::Fallback.tone(text)
    end
    render json: {
      ok: true,
      tone: result.tone,
      confidence: result.confidence,
      summary: result.summary,
      nudge: result.nudge,
      suggestion: result.suggestion
    }
  end

  # Brotherly, the writing helper: fix mistakes, polish, or rewrite the draft.
  # Five a day per member; a use only counts when Brotherly answered.
  def brotherly
    text = composer_text_keeping_lines
    return render json: { ok: false, error: "Write a sentence or two first, then I can help." }, status: :unprocessable_entity if text.length < 8

    remaining = BrotherlyUse.remaining(current_user)
    if remaining.zero?
      return render json: { ok: false, remaining: 0, error: "That's your 5 for today. Brotherly will be ready again tomorrow." }, status: :too_many_requests
    end

    result = Ai::Composer::Brotherly.call(content: text, mode: params[:mode])
    BrotherlyUse.record!(current_user)
    render json: { ok: true, mode: result.mode, text: result.text, changes: result.changes, tips: result.tips,
                   note: result.note, remaining: remaining - 1 }
  rescue StandardError => e
    Rails.logger.warn("[Brotherly] #{e.class}: #{e.message.to_s.first(300)}")
    render json: { ok: false, remaining: remaining, error: "Brotherly couldn't reach the words just now. Try again in a moment, it won't count." },
           status: :service_unavailable
  end

  def suggest_scripture
    text = composer_text
    return render json: { ok: false, error: "Add a few sentences first." }, status: :unprocessable_entity if text.length < 40

    suggestions = begin
      Ai::Composer::ScriptureSuggester.call(content: text).verses
    rescue StandardError => e
      # Busy or unreachable AI: suggest from themes in the draft instead of failing.
      Rails.logger.warn("[ScriptureSuggester] #{e.class}: #{e.message.to_s.first(300)}")
      Ai::Composer::Fallback.scripture(text)
    end
    suggestions = Ai::Composer::Fallback.scripture(text) if suggestions.empty?
    # Hydrate each suggestion with the actual verse text (KJV, cached) so the
    # composer can show the scripture itself instead of just the AI's summary.
    verses = suggestions.map do |v|
      payload = ScriptureLookup.lookup(v.reference) rescue nil
      {
        reference: payload&.dig(:reference).presence || v.reference,
        reason:    v.reason,
        text:      payload&.dig(:text).to_s,
        translation: payload&.dig(:translation).presence || "KJV"
      }
    end
    render json: { ok: true, verses: verses }
  end


  private

  # A signed-out visitor who followed someone's shared link (?ref=username):
  # greet them with the sharer's name and remember who invited them.
  def capture_share_ref
    return if user_signed_in? || params[:ref].blank? || !@post.visible_to?(nil)

    ShareReferral.capture(cookies: cookies, post: @post, ref: params[:ref], ip: request.remote_ip)
  rescue StandardError => e
    Rails.logger.warn("[share-ref] #{e.class}: #{e.message}")
    nil
  end

  def viewer_key = impression_viewer_key

  # Pulls draft text from JSON or form params for the composer assistants.
  # Strips HTML so a Trix-rendered body comes through as plain words.
  # The draft as plain text with its paragraph breaks kept (for rewriting).
  def composer_text_keeping_lines
    raw = params[:content].to_s
    raw = nested_param(:post, :content).to_s if raw.blank?
    raw = raw.gsub(%r{<br\s*/?>}i, "\n").gsub(%r{</(div|p|li|h\d)>}i, "\n")
    ActionController::Base.helpers.strip_tags(raw).to_s.gsub(/[ \t]+/, " ").gsub(/\n{3,}/, "\n\n").strip
  end

  def composer_text
    raw = params[:content].to_s
    raw = nested_param(:post, :content).to_s if raw.blank?
    ActionController::Base.helpers.strip_tags(raw).to_s.squish
  end

  def set_post
    @post = find_post_for_set
    return if performed?

    # Unpublished (draft / scheduled / archived) breaths 404 for everyone but
    # their author and staff — signed in or not.
    raise ActiveRecord::RecordNotFound, "Post not found" unless @post.readable_by?(current_user)
  end

  def find_post_for_set
    Post.friendly.find(params[:id])
  rescue ActiveRecord::RecordNotFound
    # An old address — the slug with an id on the end, from before the slug was
    # shortened — moves for good to the breath's current one (Google had these
    # as "Duplicate without user-selected canonical" / 404s).
    if (legacy = legacy_post_for(params[:id]))
      return redirect_to(post_path(legacy), status: :moved_permanently)
    end
    # Old notification emails carry post URLs baked at send time; once the
    # breath is deleted those links are dead forever. Give signed-in readers
    # a soft landing instead of the bare 404 page. Anonymous requests
    # (crawlers, garbage URLs) still get a proper 404.
    raise unless user_signed_in?

    redirect_to feed_path, alert: "That breath isn't here anymore — it may have been removed."
  end

  LEGACY_SLUG = /\A(?<base>.+)-(?<uuid>\h{8}-\h{4}-\h{4}-\h{4}-\h{12})\z/

  def legacy_post_for(param)
    match = LEGACY_SLUG.match(param.to_s)
    return unless match

    # Slug part only: post ids are integers, so the uuid can't be looked up as one.
    Post.friendly.find_by(slug: match[:base])
  end

  def post_params
    params.expect(post: [ :title, :content, :room_id, :status, :kind, :prayer_status, :flair, :long_form, :card, :anonymous, :allow_comments, :tag_list, :scheduled_for, :voice_note, :voice_duration_ms, :quoted_post_id, :page_id, images: [] ])
  end

  # Resolve ?quote=ID for the new-post flow. Only accept posts the viewer is
  # actually allowed to see (drops held / blocked posts silently) and refuse
  # quoting your own breath — that's just a thread, not a quote-repost.
  def preload_quoted_post(id)
    return unless id.present?

    candidate = Post.friendly.find_by(slug: id) || Post.find_by(id: id)
    return unless candidate
    return unless candidate.visible_to?(current_user)

    # Your own breath can be quoted too: to add a thought, or to call people to it.
    @post.quoted_post = candidate
  end

  # Defence-in-depth at submit time: only allow saving a quoted_post_id that
  # the viewer can actually see. (Quoting your own breath is fine; a breath
  # can't quote itself: the model refuses that.)
  def sanitize_quoted_post!(post)
    return unless post.quoted_post_id.present?

    target = Post.find_by(id: post.quoted_post_id)
    if target.nil? || !target.visible_to?(current_user)
      post.quoted_post_id = nil
    end
  end

  # A draft or scheduled breath sent with "Publish": a future time schedules
  # it (as in the composer); otherwise it goes out now and drops the old time.
  def schedule_or_publish(attrs)
    return if attrs[:status].to_s == "draft"

    when_at = attrs.key?(:scheduled_for) ? Time.zone.parse(attrs[:scheduled_for].to_s) : @post.scheduled_for
    if when_at.present? && when_at > Time.current
      attrs[:status] = "scheduled"
      attrs[:published_at] = nil
    elsif attrs[:status].to_s.in?(%w[published scheduled])
      attrs[:status] = "published"
      attrs[:scheduled_for] = nil
    end
  rescue ArgumentError
    attrs[:scheduled_for] = nil
  end

  def scheduled_in_future?(post)
    post.scheduled_for.present? && post.scheduled_for > Time.current
  end

  def handle_post_links
    return unless params[:linked_post_ids].present?

    # Clear existing links and create new ones
    @post.outbound_links.destroy_all

    linked_ids = params[:linked_post_ids].reject(&:blank?)
    linked_ids.each do |target_id|
      @post.outbound_links.create(target_post_id: target_id, link_type: :related)
    end
  end

  def authorize_post!
    # A page's owner and admins may also take down a post written as their page.
    page_manager = action_name == "destroy" && @post.page&.manager?(current_user)
    unless @post.user == current_user || current_user_admin? || page_manager
      redirect_to @post, alert: "You're not authorized to perform this action."
    end
  end

  def authorize_feature!
    unless current_user.admin_or_moderator?
      redirect_to @post, alert: "You're not authorized to perform this action."
    end
  end

  # After posting, go back to where the composer was opened (the feed, a room,
  # a profile), the way other social apps do, and see the new breath there.
  # Redirecting to the same page the composer sat on makes Turbo replace that
  # screen instead of pushing a new one, so the apps never strand the writer on
  # a post page with no way back. A breath put in a room goes to that room,
  # since the feed leaves room breaths out. A breath just grouped into a series
  # still opens its own page, where the "Undo" for that lives.
  def redirect_target_after_create(post)
    return drafts_path if post.draft?
    return post if flash[:series_auto].present?

    from = composer_opened_from
    return from if from && (post.room.nil? || from == room_path(post.room))
    return room_path(post.room) if post.room

    feed_path
  end

  # The page the composer was opened on, from the Referer: same site only, and
  # never the full-page composer itself or a sign-in screen.
  def composer_opened_from
    uri = URI.parse(request.referer.to_s)
    return if uri.host.present? && uri.host != request.host
    return if uri.path.blank? || uri.path.match?(%r{\A/(posts/new|posts/[^/]+/edit|users/)})

    [ uri.path, uri.query ].compact.join("?")
  rescue URI::InvalidURIError
    nil
  end

  def flash_notice_for(post)
    return "Draft saved — find it under Drafts when you're ready to come back." if post.draft?

    if post.scheduled?
      # Relative, because the server runs on UTC and the reader may not.
      return "Scheduled. It goes live in #{helpers.distance_of_time_in_words(Time.current, post.scheduled_for)}. Find it under Drafts."
    end

    "Posted."
  end

  # New accounts that have been flagged once or more get rate-limited:
  # at most 3 breaths per hour for the first 24 hours.
  def enforce_rate_limit!
    profile = current_user.risk_profile
    return unless profile

    fresh_account = current_user.created_at && current_user.created_at > 24.hours.ago
    risky = profile.respond_to?(:at_least?) && profile.at_least?(:watch)

    return unless fresh_account && risky

    recent_count = current_user.posts.where("created_at > ?", 1.hour.ago).count
    return if recent_count < 3

    redirect_to feed_path, alert: "Slow down — new accounts are limited to 3 breaths an hour. Try again in a bit."
  end
end
