# frozen_string_literal: true

# Put something from Brethreign on your status: a breath or a reel (which
# plays in the status viewer), other things (a Christmas card, an event…) later. Each shareable type says who may share
# it and how it looks; the status viewer re-checks, for every viewer, that
# they can still see it.
#
#   StatusShare.create!(user: member, shareable: post, caption: "This!", audience: :followers)
module StatusShare
  class NotShareable < StandardError; end

  TYPES = { "Post" => Post, "Reel" => Reel }.freeze

  module_function

  def find_shareable(type, id)
    klass = TYPES[type.to_s] or raise ActiveRecord::RecordNotFound
    klass.find(id)
  end

  # nil when it can be shared, otherwise why not (shown to the member).
  def refusal(user, shareable)
    case shareable
    when Post
      return "That breath isn't available." unless shareable.visible_to?(user)
      # Status audiences (followers, connections, close friends, communities)
      # aren't limited to a room's members, so only breaths anyone can read go out.
      "This breath is in a private room, so it can't go on your status." unless shareable.visible_to?(nil)
    when Reel
      "That reel isn't available." unless shareable.published?
    else
      "That can't be shared to a status."
    end
  end

  def shareable?(user, shareable) = refusal(user, shareable).nil?

  def create!(user:, shareable:, caption: nil, audience: :followers, community: nil)
    reason = refusal(user, shareable)
    raise NotShareable, reason if reason

    user.statuses.create!(kind: :shared, shareable: shareable, body: caption.to_s.strip.presence,
                          audience: audience, community: community)
  end

  # What the viewer shows for a shared status, or nil if this viewer can't see it (any more).
  def card(shareable, viewer:, helpers:, url_helpers:)
    case shareable
    when Post
      return nil unless shareable.visible_to?(viewer)

      author = shareable.anonymous? ? nil : shareable.user
      image = shareable.images.attached? ? shareable.images.first : nil
      {
        type: "Post",
        url: url_helpers.post_path(shareable),
        title: shareable.title.presence,
        excerpt: shareable.content.to_plain_text.to_s.squish.truncate(240, separator: " "),
        author: author ? author.display_name : "Anonymous",
        avatar: (helpers.avatar_src(author.profile, 96).then { |s| s.is_a?(String) ? s : url_helpers.url_for(s) } if author&.profile&.avatar&.attached?),
        initial: author ? author.username.first.upcase : "A",
        tint: helpers.avatar_tint_style(author ? author.username : "anonymous"),
        image: (helpers.photo_src(image, width: 720).then { |s| s.is_a?(String) ? s : url_helpers.url_for(s) } if image)
      }
    when Reel
      reel_card(shareable, helpers: helpers, url_helpers: url_helpers) if shareable.published?
    end
  end

  # A reel plays in the status viewer: its light file, cover and length.
  def reel_card(reel, helpers:, url_helpers:)
    author = reel.user
    poster = (url_helpers.url_for(helpers.resized_image_src(reel.poster, width: 720, crop: "limit")) if reel.poster.attached?)
    {
      type: "Reel",
      url: url_helpers.reel_path(reel),
      title: nil,
      excerpt: reel.caption.to_s.truncate(240, separator: " "),
      author: author.display_name,
      avatar: (helpers.avatar_src(author.profile, 96).then { |s| s.is_a?(String) ? s : url_helpers.url_for(s) } if author.profile&.avatar&.attached?),
      initial: author.username.first.upcase,
      tint: helpers.avatar_tint_style(author.username),
      image: poster,
      video: url_helpers.rails_blob_path(reel.video_small.attached? ? reel.video_small : reel.video, only_path: true),
      seconds: reel.seconds
    }
  end
end
