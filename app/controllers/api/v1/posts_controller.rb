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

    post = user.posts.build(title: params[:title].to_s.strip.presence, content: html_for(text, link),
                            kind: :breath, status: :published, page: page, anonymous: false,
                            moderation_status: :approved)

    image_errors = attach_images(post, urls)
    return render_error(:unprocessable_entity, "Some images couldn't be used.", details: image_errors) if image_errors.any?

    if post.save
      SeriesAutoGroup.call(post) if post.series_id.nil?
      render json: { id: post.id, url: post_url(post), status: post.status, posts_as: page&.handle || user.username },
             status: :created
    else
      render_error(:unprocessable_entity, post.errors.full_messages.to_sentence, details: post.errors.full_messages)
    end
  end

  private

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
