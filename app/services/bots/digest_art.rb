# frozen_string_literal: true

require "vips"

module Bots
  # Pictures for the digests: a 1600x900 banner (the top story's photo, or the
  # evergreen ground, darkened towards the bottom, with the kicker, title and
  # date over it) and the stories' own photos, resized for the feed.
  module DigestArt
    W = 1600
    H = 900
    GROUND = [ 11, 42, 30 ].freeze
    GOLD = [ 212, 175, 89 ].freeze
    WHITE = [ 255, 253, 247 ].freeze
    FONT = "Sora"

    module_function

    # A story's photo as JPEG bytes (at most 1600 wide), or nil.
    def photo(url, width: W, height: nil)
      return nil if url.blank?
      bytes = Http.get(url, accept: "image/*", binary: true)
      image = height ? Vips::Image.thumbnail_buffer(bytes, width, height: height, crop: :centre) : Vips::Image.thumbnail_buffer(bytes, width)
      flat(image).jpegsave_buffer(Q: 85, strip: true)
    rescue Http::Error, Vips::Error => e
      Rails.logger.info("[DigestArt] no photo from #{url}: #{e.message.to_s.first(120)}")
      nil
    end

    def banner(kicker:, title:, date:, photo_url: nil, lead: nil)
      base = photo_url && (bytes = photo(photo_url, width: W, height: H)) ? Vips::Image.new_from_buffer(bytes, "") : ground
      base = flat(base).cast(:float)
      # Darken towards the bottom so the words always read.
      g = Vips::Image.xyz(W, H)[1] / H.to_f
      a = (g**1.4) * 0.82 + 0.12
      base = base * (a * -1 + 1) + a.bandjoin([ a, a ]) * GROUND
      image = base.cast(:uchar)

      top = lead.present? ? H - 470 : H - 330
      image = write(image, kicker.to_s.upcase, x: 96, y: top, size: 34, color: GOLD, weight: "Bold")
      image = image.draw_rect(GOLD, 96, top + 45, 90, 6, fill: true)
      image = write(image, title, x: 92, y: top + 70, size: 104, color: WHITE, weight: "Bold", width: W - 190)
      image = write(image, lead.to_s.truncate(110), x: 96, y: top + 205, size: 42, color: WHITE, weight: "", width: W - 220) if lead.present?
      image = write(image, date, x: 96, y: H - 100, size: 36, color: GOLD, weight: "")
      image = write(image, "brethreign.com", x: W - 360, y: H - 100, size: 32, color: WHITE, weight: "Bold")
      image.jpegsave_buffer(Q: 88, strip: true)
    end

    def ground
      Vips::Image.black(W, H, bands: 3) + GROUND
    end

    def flat(image)
      image = image.flatten(background: GROUND) if image.has_alpha?
      image = image.colourspace(:srgb) if image.interpretation != :srgb
      image.bands == 1 ? image.bandjoin([ image, image ]) : image.extract_band(0, n: 3)
    end

    def write(image, text, x:, y:, size:, color:, weight:, width: nil)
      opts = { font: "#{FONT} #{weight} #{size}".squeeze(" "), fontfile: BrandFonts.file_for("#{FONT} #{weight}"), dpi: 72 }
      opts[:width] = width if width
      mask = Vips::Image.text(ERB::Util.html_escape(text.to_s), **opts)
      return image if mask.width.zero?
      mask = mask.embed(x, y, image.width, image.height)
      mask.ifthenelse(color, image, blend: true)
    end
  end
end
