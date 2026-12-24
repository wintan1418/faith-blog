# frozen_string_literal: true

# Flair on breaths: the small chip above a breath (Win, Question, Hiring,
# Open to work, Resource) and the feed filter it opens. "Prayer" is a filter
# only; it comes from a breath's prayer status, not from flair.
module PostFlairHelper
  def flair_filter_label(key)
    key.to_s == "prayer" ? "Prayer" : Post::FLAIRS_BY_KEY[key.to_s]&.label
  end

  def flair_filter_icon(key)
    key.to_s == "prayer" ? "pray" : Post::FLAIRS_BY_KEY[key.to_s]&.icon
  end

  # The chip on a card. Tapping it shows the feed filtered to that flair.
  def post_flair_chip(post)
    info = post.flair_info
    return unless info

    link_to feed_path(flair: info.key), class: "bflair bflair--#{info.key.dasherize}",
            data: { turbo_frame: "_top" }, aria: { label: "#{info.label}: see more breaths like this" } do
      safe_join([ render_icon(info.icon, classes: "bflair-icon"), info.label ])
    end
  end
end
