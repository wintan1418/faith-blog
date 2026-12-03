# frozen_string_literal: true

module LandingHelper
  QUOTE_LENGTH = 260

  # A member's story, shortened for the homepage card: their own words, cut on
  # a word boundary with an ellipsis (no "in.…"). The saved story is untouched.
  def landing_quote(body, length: QUOTE_LENGTH)
    text = body.to_s.squish
    return text if text.length <= length

    cut = text[0, length]
    cut = cut.include?(" ") ? cut.sub(/\s+\S*\z/, "") : text[0, length - 1]
    "#{cut.sub(/[\s[:punct:]&&[^)"”’]]+\z/, '')}…"
  end
end
