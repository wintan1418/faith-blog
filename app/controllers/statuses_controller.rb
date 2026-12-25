# frozen_string_literal: true

# Statuses: share a text card or a photo for 24 hours (new/create), watch them
# full screen (show), and react, reply, report or see who viewed (JSON, from
# the viewer). Every action checks Status.visible_to, so a direct link or a
# hand-made request never reaches a status its audience doesn't include.
class StatusesController < ApplicationController
  # Songs play through YouTube's own player (privacy-enhanced domain only).
  content_security_policy only: :show do |policy|
    policy.frame_src :self, "https://www.youtube-nocookie.com"
  end
  before_action :authenticate_user!
  before_action :set_status, only: %i[view react reply reshare report viewers destroy]

  member_rate_limit to: 10, within: 1.minute, only: :create, name: "status-create"
  member_rate_limit to: 90, within: 1.minute, only: :react, name: "status-react", json: true
  member_rate_limit to: 20, within: 1.minute, only: :reply, name: "status-reply", json: true
  member_rate_limit to: 10, within: 1.minute, only: :reshare, name: "status-reshare", json: true
  member_rate_limit to: 10, within: 1.hour, only: :report, name: "status-report", json: true

  def new
    @status = Status.new(kind: params[:kind] == "photo" ? :photo : :text, background: "evergreen", font: "sans", audience: :followers)
    # Words shared from another app ("Share to Brethreign"): the status text,
    # or a photo's caption. Plain text in a text area, so it's escaped.
    if params[:prefill].present?
      @status.body = params[:prefill].to_s.first(@status.kind_photo? ? Status::CAPTION_MAX : Status::TEXT_MAX)
    end
    @communities = current_user.communities.order(:name)
    @verse = verse_of_the_day
  end

  def create
    @status = current_user.statuses.build(status_params)
    attach_photo if @status.kind_photo?
    @status.look_up_song! if @status.song_url.present? && @status.errors.none?

    if @status.errors.none? && @status.save
      redirect_to status_viewer_path(current_user.username, status: @status.id), notice: "Your status is up for 24 hours."
    else
      @communities = current_user.communities.order(:name)
      @verse = verse_of_the_day
      render :new, status: :unprocessable_entity
    end
  end

  # Full-screen viewer: this person's statuses, then everyone after them in the strip.
  def show
    feed = StatusFeed.new(current_user)
    queue = feed.queue_from(params[:username])
    if queue.empty?
      # Not in the strip (e.g. muted): still viewable directly if the audience allows it.
      author = User.active.find_by("LOWER(username) = ?", params[:username].to_s.downcase)
      statuses = author ? Status.visible_to(current_user).where(user_id: author.id).order(:created_at)
                                .includes(:community, image_attachment: :blob).to_a : []
      queue = statuses.any? ? [ StatusFeed::Author.new(user: author, statuses: statuses, unseen: true, close: false) ] : []
    end
    return redirect_to(conversations_path, notice: "That status isn't available any more.") if queue.empty?

    @payload = viewer_payload(queue, feed, start_status: params[:status].to_i)
    # A confirmation to show on arrival ("Shared to your Status ✓"): from a
    # redirect's flash, or from the Christmas page's fetch (?shared=…).
    toast = flash[:notice].presence || params[:shared].to_s.first(80).presence
    @payload[:toast] = toast if toast
    @first = queue.first
  end

  def destroy
    return head(:not_found) unless @status.mine?(current_user)

    @status.image.purge_later if @status.image.attached?
    @status.destroy
    respond_to do |format|
      format.json { render json: { ok: true } }
      format.html { redirect_to conversations_path, notice: "Status deleted." }
    end
  end

  def view
    unless @status.mine?(current_user)
      StatusView.create_or_find_by!(status_id: @status.id, viewer_id: current_user.id)
    end
    head :no_content
  rescue ActiveRecord::RecordNotUnique
    head :no_content
  end

  def react
    return render(json: { ok: false }, status: :unprocessable_entity) if @status.mine?(current_user)

    kind = params[:kind].to_s
    return render(json: { ok: false, error: "Unknown reaction" }, status: :unprocessable_entity) unless Status::REACTIONS.key?(kind)

    reaction = @status.status_reactions.find_by(user_id: current_user.id)
    if reaction&.kind == kind
      reaction.destroy
      mine = nil
    elsif reaction
      reaction.update!(kind: kind)
      mine = kind
    else
      @status.status_reactions.create!(user: current_user, kind: kind)
      mine = kind
    end
    notify_reaction if mine
    render json: { ok: true, mine: mine }
  rescue ActiveRecord::RecordNotUnique
    render json: { ok: true, mine: kind }
  end

  # A reply goes to the author's inbox as a chat message, quoting the status.
  def reply
    author = @status.user
    text = params[:body].to_s.strip.first(1_000)
    error = if @status.mine?(current_user) then "You can't reply to your own status."
    elsif text.blank? then "Write a reply first."
    elsif !author.status_replies_allowed? then "#{author.display_name} has turned off replies."
    elsif !current_user.connected_with?(author) then "Connect with #{author.display_name} to reply."
    elsif MessageBlock.between?(current_user, author) then "You can't message #{author.display_name}."
    end
    return render(json: { ok: false, error: error }, status: :unprocessable_entity) if error

    conversation = Conversation.find_or_create_between!(current_user, author)
    message = conversation.messages.build(sender: current_user, body: text, status: @status, status_quote: @status.quote_snapshot)
    if message.save
      render json: { ok: true, conversation: conversation_path(conversation) }
    else
      render json: { ok: false, error: message.errors.full_messages.to_sentence }, status: :unprocessable_entity
    end
  end

  # Put someone's status on your own (Status#reshare_refusal says when not):
  # the same text card, photo or breath, marked as shared from them.
  def reshare
    error = @status.reshare_refusal(current_user)
    return render(json: { ok: false, error: error }, status: :unprocessable_entity) if error

    audience = params[:audience].to_s.presence_in(%w[followers connections close_friends]) || "followers"
    copy = current_user.statuses.build(kind: @status.kind, body: @status.body, background: @status.background, font: @status.font,
                                       card: @status.card, audience: audience, shareable: @status.shareable,
                                       soundtrack_key: @status.soundtrack_key, soundtrack_start: @status.soundtrack_start,
                                       song_url: @status.song_url, song_title: @status.song_title, song_artist: @status.song_artist,
                                       song_youtube_id: @status.song_youtube_id, song_start: @status.song_start,
                                       reshared_from: @status.reshared_from || @status.user, reshare_of: @status)
    copy_photo(copy) if @status.kind_photo?
    if copy.save
      render json: { ok: true, url: status_viewer_path(current_user.username, status: copy.id) }
    else
      render json: { ok: false, error: copy.errors.full_messages.to_sentence }, status: :unprocessable_entity
    end
  end

  def report
    return head(:unprocessable_entity) if @status.mine?(current_user)

    report = current_user.reports.build(reportable: @status, reason: params[:reason].to_s.strip.presence || "Reported from the status viewer.")
    report.reason = report.reason.ljust(10, ".") if report.reason.length < 10
    if report.save
      render json: { ok: true }
    else
      render json: { ok: false, error: report.errors.full_messages.to_sentence }, status: :unprocessable_entity
    end
  end

  # Who saw your status and what they did (the author only): the numbers for
  # the insight tiles, then each viewer with their reaction, and whether they
  # replied or reshared it.
  def viewers
    return head(:not_found) unless @status.mine?(current_user)

    reactions = @status.status_reactions.pluck(:user_id, :kind).to_h
    repliers = Message.where(status_id: @status.id).distinct.pluck(:sender_id).to_set
    resharers = @status.reshares.pluck(:user_id).to_set
    views = @status.status_views.includes(viewer: { profile: { avatar_attachment: :blob } }).order(created_at: :desc).limit(200)
    render json: {
      count: @status.views_count,
      stats: { views: @status.views_count, reactions: reactions.size, replies: repliers.size, reshares: resharers.size },
      expires: expires_label(@status),
      people: views.filter_map do |view|
        next unless view.viewer

        person_json(view.viewer).merge(reaction: Status::REACTIONS[reactions[view.viewer_id]], at: helpers.time_ago_short(view.created_at),
                                       replied: repliers.include?(view.viewer_id), reshared: resharers.include?(view.viewer_id))
      end
    }
  end

  private

  def set_status
    @status = Status.visible_to(current_user).find_by(id: params[:id])
    return if @status

    respond_to do |format|
      format.json { render json: { ok: false, error: "That status isn't available any more." }, status: :not_found }
      format.any { redirect_to conversations_path, notice: "That status isn't available any more." }
    end
  end

  def status_params
    permitted = params.require(:status).permit(:kind, :body, :background, :font, :card, :audience, :community_id, :soundtrack_key, :soundtrack_start, :song_url, :song_start)
    permitted[:card] = permitted[:card].presence
    permitted[:card] = nil if permitted[:card] == "christmas" # only /christmas makes those
    permitted[:community_id] = nil unless permitted[:audience] == "community"
    permitted
  end

  def attach_photo
    upload = params.dig(:status, :image)
    result = StatusImage.process(upload)
    @status.image.attach(io: result.io, filename: result.filename, content_type: result.content_type)
    @status.assign_attributes(image_width: result.width, image_height: result.height, placeholder: result.placeholder)
  rescue StatusImage::Invalid => e
    @status.errors.add(:image, e.message.sub(/\A[A-Z]/, &:downcase).then { |m| m.start_with?("choose") ? "is needed for a photo status" : "— #{m}" })
  end

  # Its own copy of the photo, so deleting either status never takes the other's picture.
  def copy_photo(copy)
    blob = @status.image.blob
    copy.image.attach(io: StringIO.new(blob.download), filename: blob.filename.to_s, content_type: blob.content_type)
    copy.assign_attributes(image_width: @status.image_width, image_height: @status.image_height, placeholder: @status.placeholder)
  end

  # One alert per status for its author, refreshed as reactions come in.
  def notify_reaction
    author = @status.user
    existing = Notification.unread.find_by(user_id: author.id, notifiable: @status, notification_type: :status_reaction)
    if existing
      existing.update_columns(actor_id: current_user.id, updated_at: Time.current)
    else
      Notification.create(user: author, actor: current_user, notifiable: @status, notification_type: :status_reaction)
    end
  end

  # The feed's verse of the day (same pick: the admin's Living Scriptures, one per Lagos day).
  def verse_of_the_day
    verses = BibleVerse.active.ordered.limit(20).to_a
    verse = verses.any? ? verses[LagosDay.today.yday % verses.size] : nil
    return "“He gives strength to the weary, and increases the power of the weak.” Isaiah 40:29" unless verse

    "“#{BibleVerse.clean_text(verse.text).to_s.squish.truncate(200)}” #{BibleVerse.clean_reference(verse.reference)}"
  rescue StandardError
    nil
  end

  def expires_label(status)
    left = status.expires_at - Time.current
    return "Disappears in under a minute" if left < 1.minute
    return "Disappears in #{(left / 1.minute).ceil}m" if left < 1.hour

    "Disappears in #{(left / 1.hour).floor}h"
  end

  # "Read the chapter": the reference and its page, from the words.
  def verse_json(status)
    ref = status.scripture_reference
    { label: ref.to_s, url: scripture_page_path(ref.slug) } if ref
  end

  def person_json(user)
    profile = user.profile
    {
      id: user.id, username: user.username, name: user.display_name,
      avatar: (helpers.avatar_src(profile, 96).then { |s| s.is_a?(String) ? s : url_for(s) } if profile&.avatar&.attached?),
      initial: user.username.first.upcase, tint: helpers.avatar_tint_style(user.username)
    }
  end

  def image_url(status)
    return nil unless status.image.attached?

    src = helpers.photo_src(status.image, width: 1080)
    src.is_a?(String) ? src : url_for(src)
  end

  def viewer_payload(queue, feed, start_status:)
    connection_ids = current_user.connection_ids.to_set
    all_ids = queue.flat_map { |a| a.statuses.map(&:id) }
    my_reactions = StatusReaction.where(user_id: current_user.id, status_id: all_ids).pluck(:status_id, :kind).to_h
    praying = StatusReaction.where(status_id: all_ids, kind: "prayed").group(:status_id).count
    {
      me: current_user.username,
      start: start_status,
      csrf: form_authenticity_token,
      shareBase: join_invite_url(current_user.username),
      qr: ShareCard.qr_modules(join_invite_url(current_user.username)),
      reactions: Status::REACTIONS.map { |k, v| { kind: k, mark: v, label: Status::REACTION_LABELS[k] } },
      authors: queue.map do |author|
        mine = author.user.id == current_user.id
        person_json(author.user).merge(
          mine: mine,
          canReply: !mine && author.user.status_replies_allowed? && connection_ids.include?(author.user.id),
          canReshare: !mine && author.user.status_reshares_allowed?,
          statuses: author.statuses.map do |s|
            {
              id: s.id, kind: s.kind, body: s.body, background: s.background_css, color: s.text_color,
              font: s.font || "sans", card: s.card, cardLabel: Status::CARD_LABELS[s.card], image: image_url(s), placeholder: s.placeholder,
              verse: verse_json(s), praying: (praying[s.id].to_i if s.prayer_request?),
              width: s.image_width, height: s.image_height, ago: helpers.time_ago_short(s.created_at),
              seen: mine || feed.seen_ids.include?(s.id), myReaction: (my_reactions[s.id] unless mine),
              audience: (s.audience_label if mine), views: (s.views_count if mine),
              reactionsCount: (s.reactions_count if mine),
              reshareable: !mine && s.for_followers? && (s.reshared_from.nil? || s.reshared_from.status_reshares_allowed?),
              resharedFrom: s.reshared_from&.display_name,
              track: s.soundtrack&.as_json, trackStart: s.soundtrack_start.to_i,
              shared: (StatusShare.card(s.shareable, viewer: current_user, helpers: helpers, url_helpers: self) if s.kind_shared? && s.shareable),
              song: (s.song_url.present? ? { url: s.song_url, title: s.song_title, artist: s.song_artist, service: SongLink::LABELS[s.song_service],
                                             youtubeId: s.song_youtube_id, start: s.song_start.to_i } : nil)
            }
          end
        )
      end
    }
  end
end
