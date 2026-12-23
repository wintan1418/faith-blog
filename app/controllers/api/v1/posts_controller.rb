# frozen_string_literal: true

# /api/v1/posts: make, list, read, edit and delete breaths from another tool
# (a GoHighLevel workflow, Zapier, Make, n8n, a script). Same rules as the
# composer: the same validations, clean-language check, page permissions and
# AI moderation (a breath goes live at once; moderation runs in the
# background, and again after an edit).
#
# Fields for POST (and PATCH):
#   content     the text (or `text`). Plain text: blank lines start a new
#               paragraph. Required on POST unless there's a link.
#   title       optional, up to 200 characters.
#   image_urls  optional; up to Post::MAX_IMAGES https links (array or
#               comma-separated). Downloaded safely by RemoteImageFetcher.
#               On PATCH the list replaces the post's pictures ([] removes them).
#   link        optional; added on its own line at the end.
#   page        POST only: page handle to post as (overrides the token's page).
#   publish_at  optional ISO 8601 time, in the future (up to a year): the
#               breath is scheduled and goes live then.
#   status      PATCH only, for a scheduled or draft breath: "published" puts
#               it out now, "draft" takes it off the schedule.
#
# Sent twice? Tools like GoHighLevel and Zapier resend a webhook when the
# answer is slow. The same post from the same token within 10 minutes (or
# the same Idempotency-Key header within a day) gets the first post back
# (200, "duplicate": true) instead of a second copy.
#
# A token sees the breaths it can speak for: a page token, that page's; a
# personal token, the member's own and those they wrote as a page they still
# help run (never anonymous ones). Anything else is a 404, so a token can't
# tell whether someone else's post exists.
class Api::V1::PostsController < Api::V1::BaseController
  MAX_LIMIT = 50
  DEFAULT_LIMIT = 20
  SCHEDULE_AHEAD = 1.year

  before_action -> { require_scope!("posts:read") }, only: %i[index show]
  before_action -> { require_scope!("posts:write") }, only: %i[create update destroy]
  before_action :set_post, only: %i[show update destroy]

  # GET /api/v1/posts?limit=20&cursor=...&status=published|scheduled|draft
  def index
    limit = params[:limit].present? ? params[:limit].to_i.clamp(1, MAX_LIMIT) : DEFAULT_LIMIT
    posts = visible_posts.order(id: :desc)
    if params[:status].present?
      wanted = params[:status].to_s
      return render_error(:bad_request, "status can be published, scheduled or draft.") unless %w[published scheduled draft].include?(wanted)

      posts = posts.where(status: wanted)
    end
    posts = posts.where(id: ...params[:cursor].to_i) if params[:cursor].present?
    page = posts.limit(limit + 1).with_attached_images.includes(:page, :rich_text_content).to_a
    more = page.size > limit
    page = page.first(limit)
    render json: { posts: page.map { |post| post_json(post) }, next_cursor: (more ? page.last.id.to_s : nil) }
  end

  # GET /api/v1/posts/:id
  def show
    render json: post_json(@post)
  end

  def create
    user = current_api_user
    return render_error(:too_many_requests, "New accounts can post 3 times an hour. Try again in a bit.") if new_account_limited?(user)

    page, page_error = chosen_page(user)
    return render_error(:unprocessable_entity, page_error) if page_error

    text = (params[:content].presence || params[:text]).to_s.strip
    link = params[:link].to_s.strip
    return render_error(:unprocessable_entity, "content can't be empty. Send some text, a link, or both.") if text.blank? && link.blank?
    return render_error(:unprocessable_entity, link_error) if link.present? && !valid_link?(link)

    urls = image_urls
    return render_error(:unprocessable_entity, too_many_images_error) if urls.size > Post::MAX_IMAGES

    publish_at, time_error = publish_at_param
    return render_error(:unprocessable_entity, time_error) if time_error

    replay_key = replay_key_for(text, link, urls, page, publish_at)
    if (existing = replayed_post(user, replay_key))
      return render json: post_json(existing).merge(duplicate: true), status: :ok
    end

    post = user.posts.build(title: params[:title].to_s.strip.presence, content: html_for(text, link),
                            kind: :breath, status: :published, page: page, anonymous: false,
                            moderation_status: :approved)
    schedule(post, publish_at) if publish_at

    image_errors = attach_images(post, urls)
    return render_error(:unprocessable_entity, "Some images couldn't be used.", details: image_errors) if image_errors.any?

    if post.save
      SeriesAutoGroup.call(post) if post.series_id.nil? && post.published?
      Rails.cache.write(replay_key, post.id, expires_in: replay_window)
      render json: post_json(post), status: :created
    else
      render_invalid(post)
    end
  end

  # PATCH /api/v1/posts/:id: only the fields sent change. Sending content
  # rewrites the whole text (with `link` if given); image_urls replaces the
  # pictures.
  def update
    post = @post
    if params.key?(:content) || params.key?(:text) || params.key?(:link)
      text = (params[:content].presence || params[:text]).to_s.strip
      link = params[:link].to_s.strip
      return render_error(:unprocessable_entity, "content can't be empty. Send some text, a link, or both.") if text.blank? && link.blank?
      return render_error(:unprocessable_entity, link_error) if link.present? && !valid_link?(link)

      post.content = html_for(text, link)
    end
    post.title = params[:title].to_s.strip.presence if params.key?(:title)

    status_error = apply_status_change(post)
    return render_error(:unprocessable_entity, status_error) if status_error

    if params.key?(:image_urls)
      urls = image_urls
      return render_error(:unprocessable_entity, too_many_images_error) if urls.size > Post::MAX_IMAGES

      blobs, image_errors = fetch_blobs(urls)
      return render_error(:unprocessable_entity, "Some images couldn't be used.", details: image_errors) if image_errors.any?

      post.images = blobs
    end

    if post.save
      render json: post_json(post)
    else
      render_invalid(post)
    end
  end

  # DELETE /api/v1/posts/:id: gone for good, as when it's deleted in the app.
  def destroy
    @post.destroy!
    render json: { id: @post.id, deleted: true }
  end

  private

  # The breaths this token speaks for (see the class comment).
  def visible_posts
    scope = Post.where(user_id: current_api_user.id, anonymous: false)
    return scope.where(page_id: api_token.page_id) if api_token.page_id

    scope.where(page_id: [ nil, *current_api_user.postable_pages.map(&:id) ])
  end

  def set_post
    @post = visible_posts.find_by(id: params[:id].to_s[/\A\d+\z/]) || visible_posts.find_by!(slug: params[:id].to_s)
  end

  def post_json(post)
    images = post.images.attached? ? post.images.map { |image| rails_blob_url(image) } : []
    {
      id: post.id,
      url: post_url(post),
      status: post.status,
      posts_as: post.page&.handle || current_api_user.username,
      title: post.title,
      content: post.content.to_plain_text.strip,
      image_urls: images,
      publish_at: post.scheduled? ? post.scheduled_for&.iso8601 : nil,
      published_at: post.published_at&.iso8601,
      created_at: post.created_at&.iso8601,
      updated_at: post.updated_at&.iso8601,
      likes: post.likes_count.to_i,
      comments: post.comments_count.to_i,
      views: post.views_count.to_i,
      held_for_review: !post.moderation_approved?
    }
  end

  # Turns model errors into messages that use the API's own field names.
  FIELD_NAMES = { "images" => "image_urls", "content" => "content", "title" => "title" }.freeze

  def render_invalid(post)
    messages = post.errors.map do |error|
      field = FIELD_NAMES.fetch(error.attribute.to_s, error.attribute.to_s.humanize(capitalize: false))
      case error.type
      when :too_long then "#{field} is too long, #{error.options[:count]} characters at most"
      when :blank then "#{field} can't be empty"
      when :base then error.message
      else error.attribute == :base ? error.message : "#{field} #{error.message}"
      end
    end
    render_error(:unprocessable_entity, messages.to_sentence.upcase_first, details: messages)
  end

  # publish_at: [time, nil], [nil, nil] when absent, or [nil, message].
  def publish_at_param
    raw = params[:publish_at].to_s.strip
    return [ nil, nil ] if raw.blank?

    time = Time.iso8601(raw)
    return [ nil, "publish_at must be in the future." ] if time <= 1.minute.from_now
    return [ nil, "publish_at can be up to a year ahead." ] if time > SCHEDULE_AHEAD.from_now

    [ time, nil ]
  rescue ArgumentError
    [ nil, "publish_at must be an ISO 8601 time with a time zone, like 2027-01-01T09:00:00Z." ]
  end

  def schedule(post, time)
    post.status = :scheduled
    post.scheduled_for = time
    post.published_at = nil
  end

  # PATCH status / publish_at. A breath that's already live stays live.
  def apply_status_change(post)
    wants_time = params.key?(:publish_at) && params[:publish_at].present?
    wanted = params[:status].to_s.presence
    return nil unless wants_time || wanted
    if post.published?
      return "This breath is already live, so it can't be scheduled." if wants_time
      return nil if wanted == "published"

      return "A live breath can't go back to a draft. Delete it instead."
    end

    if wants_time
      time, error = publish_at_param
      return error if error

      schedule(post, time)
    elsif wanted == "published"
      post.status = :published
      post.scheduled_for = nil
    elsif wanted == "draft"
      post.status = :draft
      post.scheduled_for = nil
    else
      return "status can be published or draft."
    end
    nil
  end

  def link_error = "link must start with http:// or https://"
  def too_many_images_error = "image_urls can have at most #{Post::MAX_IMAGES} links"
  def valid_link?(link) = link.match?(%r{\Ahttps?://\S+\z}i)

  def idempotency_key = request.headers["Idempotency-Key"].to_s.strip.first(200).presence

  def replay_window = idempotency_key ? 24.hours : 10.minutes

  # What makes two requests "the same post" for this token.
  def replay_key_for(text, link, urls, page, publish_at)
    basis = if idempotency_key
      [ "key", idempotency_key ]
    else
      [ "same", params[:title].to_s.strip, text, link, urls, page&.id, publish_at&.iso8601 ].compact
    end
    "api-post:#{api_token.id}:#{OpenSSL::Digest::SHA256.hexdigest(basis.to_json)}"
  end

  def replayed_post(user, key)
    id = Rails.cache.read(key)
    id && user.posts.find_by(id: id)
  end

  # The page this breath speaks as: `page` in the request, else the token's.
  # Either way it must be a page the member helps run.
  def chosen_page(user)
    handle = params[:page].to_s.strip.delete_prefix("@")
    if handle.present?
      page = user.postable_pages.find { |p| p.handle.casecmp?(handle) }
      return [ nil, "You can't post as @#{handle}. Pick a page you help run." ] unless page

      return [ page, nil ]
    end
    return [ nil, nil ] unless api_token.page_id

    page = user.postable_pages.find { |p| p.id == api_token.page_id }
    page ? [ page, nil ] : [ nil, "This token posts as a page you no longer help run. Make a new token." ]
  end

  def image_urls
    raw = params[:image_urls]
    list = raw.is_a?(Array) ? raw : raw.to_s.split(",")
    list.map { |url| url.to_s.strip }.compact_blank.uniq
  end

  def attach_images(post, urls)
    urls.each_with_index.filter_map do |url, index|
      image = RemoteImageFetcher.fetch(url)
      post.images.attach(io: image.io, filename: image.filename, content_type: image.content_type)
      nil
    rescue RemoteImageFetcher::Error => e
      "Image #{index + 1} #{e.message}."
    end
  end

  # For an edit: download every picture first, so a bad link changes nothing.
  def fetch_blobs(urls)
    errors = []
    blobs = urls.each_with_index.filter_map do |url, index|
      image = RemoteImageFetcher.fetch(url)
      ActiveStorage::Blob.create_and_upload!(io: image.io, filename: image.filename, content_type: image.content_type)
    rescue RemoteImageFetcher::Error => e
      errors << "Image #{index + 1} #{e.message}."
      nil
    end
    [ blobs, errors ]
  end

  # Plain text to the rich text the composer makes: escaped, a paragraph per
  # blank-line block, single line breaks kept.
  def html_for(text, link)
    blocks = text.split(/\r?\n\s*\r?\n/).map(&:strip).compact_blank
    blocks << link if link.present?
    blocks.map { |block| "<div>#{ERB::Util.html_escape(block).gsub(/\r?\n/, '<br>')}</div>" }.join("<div><br></div>")
  end

  # The same brake the composer has: a brand-new account that looks risky
  # gets 3 breaths an hour.
  def new_account_limited?(user)
    profile = user.risk_profile
    return false unless profile && user.created_at && user.created_at > 24.hours.ago
    return false unless profile.respond_to?(:at_least?) && profile.at_least?(:watch)

    user.posts.where("created_at > ?", 1.hour.ago).count >= 3
  end
end
