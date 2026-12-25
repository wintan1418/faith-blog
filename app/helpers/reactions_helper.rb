# frozen_string_literal: true

module ReactionsHelper
  # An emoji picker that costs nothing until it's opened. Every breath card,
  # comment and chat message has one, and a live <emoji-picker> opens the
  # emoji database (IndexedDB) and re-checks its data on the CDN as soon as it
  # is on the page: a feed of 20 breaths did that 20 times on every visit,
  # which made switching Feed ↔ Inbox hang on phones. Inside a <template> the
  # browser doesn't build it; the controllers turn it into a real picker the
  # first time someone opens it (lazy_libs.js#materializeEmojiPicker).
  #
  # The emoji list comes from our own server (public/emoji-picker, the
  # emoji-picker-element-data file), not jsDelivr: a first open used to wait on
  # that download. lazy_libs.js loads it into the browser while the page is
  # idle on chat pages, marked by prebuild: true (the composer's picker, the
  # one people open most); that picker is built on the first touch of its
  # button, so it shows at once.
  EMOJI_DATA_PATH = "/emoji-picker/en-1.9.0.json"

  def lazy_emoji_picker(prebuild: false, **attributes)
    picker = tag.emoji_picker(**attributes, "data-source": EMOJI_DATA_PATH)
    tag.template(picker, data: { emoji_picker_template: true, emoji_picker_prebuild: (true if prebuild) })
  end

  # Facebook / LinkedIn-style "who reacted" label for a hover tooltip.
  # Given the Like records for a single emoji (user preloaded), returns up to
  # `limit` usernames then "and N others". Pass `total` when `likes` is only
  # the first few of a larger group.
  REACTOR_TOOLTIP_LIMIT = 12

  def reactor_names_label(likes, limit: REACTOR_TOOLTIP_LIMIT, total: nil)
    names = likes.filter_map { |like| like.user&.username }
    return "" if names.empty?

    total = [ total.to_i, names.size ].max
    if total <= limit
      names.to_sentence
    else
      shown   = names.first(limit)
      hidden  = total - shown.size
      "#{shown.join(', ')} and #{hidden} #{'other'.pluralize(hidden)}"
    end
  end

  # [[emoji, count], ...] for a post, most-used first (ties: the emoji used
  # first). From the `reaction_tallies` GROUP BY, preloaded for feed cards.
  def reaction_counts_for(post)
    post.reaction_tallies.to_a
        .sort_by { |row| [ -row.tally.to_i, row.first_like_id.to_i ] }
        .map { |row| [ row.reaction_emoji, row.tally.to_i ] }
  end

  # The signed-in viewer's Like on a post, or nil. Uses the preloaded
  # `viewer_like` when it was loaded for this viewer.
  def my_reaction_to(post)
    return nil unless user_signed_in?
    return post.viewer_like if Current.user&.id == current_user.id

    current_user.likes.find_by(likeable: post)
  end

  # The first few reactors per emoji (for the tooltip), one small query each.
  def reactors_by_emoji(post, emojis, limit: REACTOR_TOOLTIP_LIMIT)
    emojis.index_with do |emoji|
      post.likes.where(reaction_emoji: emoji).includes(:user).order(:id).limit(limit).to_a
    end
  end
end
