# frozen_string_literal: true

# POST /api/v1/posts: publish a breath from another tool (a GoHighLevel
# workflow, Zapier, Make, a script). Same rules as the composer: the same
# validations, clean-language check, page permissions and AI moderation
# (the breath goes live at once; moderation runs in the background).
#
# JSON (or form) fields:
#   content    the text (or `text`); required. Plain text: blank lines start
#              a new paragraph.
#   title      optional, up to 200 characters.
#   image_urls optional; up to Post::MAX_IMAGES https links (array or
#              comma-separated). Downloaded safely by RemoteImageFetcher.
#   link       optional; added on its own line at the end.
#   page       optional page handle to post as (overrides the token's page).
#
# Sent twice? Tools like GoHighLevel and Zapier resend a webhook when the
# answer is slow. The same post from the same token within 10 minutes (or
# the same Idempotency-Key header within a day) gets the first post back
# (200, "duplicate": true) instead of a second copy.
class Api::V1::PostsController < Api::V1::BaseController
  before_action -> { require_scope!("posts:write") }

  def create
    user = current_api_user
    return render_error(:too_many_requests, "New accounts can post 3 times an hour. Try again in a bit.") if new_account_limited?(user)

    page, page_error = chosen_page(user)
    return render_error(:unprocessable_entity, page_error) if page_error

    text = (params[:content].presence || params[:text]).to_s.strip
    link = params[:link].to_s.strip
    return render_error(:unprocessable_entity, "content can't be blank") if text.blank? && link.blank?
    return render_error(:unprocessable_entity, "link must start with http:// or https://") if link.present? && !link.match?(%r{\Ahttps?://\S+\z}i)

    urls = image_urls
    if urls.size > Post::MAX_IMAGES
      return render_error(:unprocessable_entity, "image_urls can have at most #{Post::MAX_IMAGES} links")
    end

    replay_key = replay_key_for(text, link, urls, page)
    if (existing = replayed_post(user, replay_key))
      return render json: post_json(existing, page, user).merge(duplicate: true), status: :ok
    end

    post = user.posts.build(title: params[:title].to_s.strip.presence, content: html_for(text, link),
                            kind: :breath, status: :published, page: page, anonymous: false,
                            moderation_status: :approved)

    image_errors = attach_images(post, urls)
    return render_error(:unprocessable_entity, "Some images couldn't be used.", details: image_errors) if image_errors.any?

    if post.save
      SeriesAutoGroup.call(post) if post.series_id.nil?
      Rails.cache.write(replay_key, post.id, expires_in: replay_window)
      render json: post_json(post, page, user), status: :created
    else
      render_error(:unprocessable_entity, post.errors.full_messages.to_sentence, details: post.errors.full_messages)
    end
  end

  private

  def post_json(post, page, user)
    { id: post.id, url: post_url(post), status: post.status, posts_as: page&.handle || user.username }
  end

  def idempotency_key = request.headers["Idempotency-Key"].to_s.strip.first(200).presence

  def replay_window = idempotency_key ? 24.hours : 10.minutes

  # What makes two requests "the same post" for this token.
  def replay_key_for(text, link, urls, page)
    basis = idempotency_key ? [ "key", idempotency_key ] : [ "same", params[:title].to_s.strip, text, link, urls, page&.id ]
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
