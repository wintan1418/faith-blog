# frozen_string_literal: true

module LandingHelper
  QUOTE_LENGTH = 260

  # A QR code a computer visitor scans with their phone: it opens
  # brethreign.com/download, which sends the phone to its own store and
  # counts the scan under `ref`. Drawn once per ref per boot.
  def download_qr_svg(ref)
    @download_qr ||= {}
    @download_qr[ref] ||= RQRCode::QRCode.new("https://brethreign.com/download?ref=#{ref}", level: :m)
                                         .as_svg(color: "07120d", shape_rendering: "crispEdges", module_size: 4,
                                                 standalone: true, use_path: true, viewbox: true).html_safe # rubocop:disable Rails/OutputSafety
  end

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
