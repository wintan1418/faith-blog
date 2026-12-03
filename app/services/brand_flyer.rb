# frozen_string_literal: true

require "vips"

# The Brethreign Daily flyer (1080x1350): one punchy line, with the old way
# struck through in gold and the new way large in mint. Brand colours and
# type from the Brand Identity Manual (Space, Warmth, Breathe, Truth).
module BrandFlyer
  W = 1080
  H = 1350
  PAD = 96
  SPACE = [ 7, 18, 13 ].freeze
  WARMTH = [ 245, 241, 230 ].freeze
  DIM = [ 150, 160, 152 ].freeze
  BREATHE = [ 60, 219, 157 ].freeze
  REIGN = [ 13, 106, 75 ].freeze
  TRUTH = [ 212, 175, 89 ].freeze
  ICON = Rails.root.join("public/icon.png")

  module_function

  def render(lead:, strike:, keep:, date: Date.current)
    img = background
    img = header(img, date)

    width = W - 2 * PAD
    lead_size = fit_size(lead.presence || strike, "Author Bold", width, 92)
    lead_img = lead.present? ? mask(lead, "Author Bold", lead_size) : nil
    strike_size = [ fit_size(strike, "Author Bold", width - 20, 104), lead_size + 12 ].min
    strike_img = mask(strike, "Author Bold", strike_size)
    keep_img = mask(keep, "Fraunces Italic", fit_size(keep, "Fraunces Italic", width, 150))

    gap = 40
    block = [ lead_img, strike_img, keep_img ].compact.sum(&:height) + gap * ([ lead_img, strike_img, keep_img ].compact.size - 1)
    y = 280 + [ (H - 280 - 250 - block) / 2, 0 ].max

    if lead_img
      img = paint(img, lead_img, PAD, y, WARMTH)
      y += lead_img.height + gap
    end
    img = paint(img, strike_img, PAD, y, DIM)
    img = strike_through(img, PAD - 14, y + strike_img.height * 0.55, strike_img.width + 28, (strike_size / 10.0).round)
    y += strike_img.height + gap
    img = paint(img, keep_img, PAD, y, BREATHE)
    img = underline(img, PAD + 4, y + keep_img.height + 14, [ keep_img.width * 0.42, 260 ].max.round)
    img = sparkle(img, [ PAD + keep_img.width + 34, W - PAD - 10 ].min, y + 18, 30)
    img = sparkle(img, [ PAD + keep_img.width + 6, W - PAD - 40 ].min, y - 22, 14)

    footer(img).jpegsave_buffer(Q: 92, strip: true)
  end

  def background
    img = Vips::Image.black(W, H, bands: 3) + SPACE
    img = glow(img, W - 140, 220, 420, BREATHE, 0.20)
    img = glow(img, 120, H - 260, 360, TRUTH, 0.10)
    # Breath rings in the corner, like the app's breathing intro.
    [ 150, 230, 310, 390 ].each_with_index do |r, i|
      ring = Vips::Image.black(W, H).draw_circle(255, W - 120, 210, r, fill: false)
      ring = ring.add(Vips::Image.black(W, H).draw_circle(255, W - 120, 210, r + 1, fill: false))
      img = blend(img, ring, BREATHE, 0.16 - i * 0.03)
    end
    img
  end

  def glow(img, cx, cy, r, color, strength)
    m = Vips::Image.black(W, H).draw_circle(255, cx, cy, r, fill: true).gaussblur(r / 2.5)
    blend(img, m, color, strength)
  end

  # Mix `color` into img where mask (0-255) is set, at `alpha`.
  def blend(img, mask, color, alpha)
    a = mask.cast(:float) / 255.0 * alpha
    (img * (a * -1 + 1) + a.bandjoin([ a, a ]) * color).cast(:uchar)
  end

  def header(img, date)
    icon = Vips::Image.new_from_file(ICON.to_s).thumbnail_image(72)
    icon = icon.flatten(background: SPACE) if icon.has_alpha?
    img = img.insert(icon.extract_band(0, n: 3), PAD, 92)
    img = paint(img, mask("Brethreign", "Author Bold", 44), PAD + 92, 104, WARMTH)
    label = "DAILY  ·  #{date.strftime('%a %-d %b').upcase}"
    paint(img, mask(label, "Sora Bold", 22, spacing: 4), PAD, 196, TRUTH)
  end

  def footer(img)
    y = H - 220
    img = img.draw_rect(REIGN, PAD, y, W - 2 * PAD, 2, fill: true)
    img = paint(img, mask("Find your people. Find room to breathe.", "Fraunces Italic", 38), PAD, y + 34, WARMTH)
    img = paint(img, mask("brethreign.com", "Sora Bold", 30), PAD, y + 100, BREATHE)
    tag = mask("#BrethreignDaily", "Sora SemiBold", 26)
    paint(img, tag, W - PAD - tag.width, y + 104, DIM)
  end

  # A hand-drawn gold marker strike: thick, tilted up, with a slight wobble.
  def strike_through(img, x, y, w, thickness)
    m = Vips::Image.black(W, H)
    rise = 22
    (0..w).step(3) do |i|
      t = i / w.to_f
      py = (y + rise / 2.0 - rise * t + 2.5 * Math.sin(t * 9)).round
      m = m.draw_circle(255, x + i, py, thickness / 2, fill: true)
    end
    blend(img, m, TRUTH, 0.96)
  end

  # A four-point gold sparkle centred on (cx, cy).
  def sparkle(img, cx, cy, r)
    m = Vips::Image.black(W, H)
    (-r..r).each do |d|
      w = ((1 - d.abs / r.to_f)**1.6 * r / 3.2).round
      next if w < 1

      m = m.draw_circle(255, cx + d, cy, w, fill: true).draw_circle(255, cx, cy + d, w, fill: true)
    end
    blend(img, m, TRUTH, 1.0)
  end

  def underline(img, x, y, w)
    m = Vips::Image.black(W, H)
    (0..w).step(3) { |i| m = m.draw_circle(255, x + i, (y + 3 * Math.sin(i / 38.0)).round, 3, fill: true) }
    blend(img, m, TRUTH, 0.85)
  end

  def mask(str, font, size, spacing: 0)
    body = ERB::Util.html_escape(str.to_s)
    body = "<span letter_spacing='#{spacing * 1024}'>#{body}</span>" if spacing.positive?
    Vips::Image.text(body, font: "#{font} #{size}", fontfile: BrandFonts.file_for(font), dpi: 72)
  end

  def fit_size(str, font, width, max)
    size = max
    size -= 4 while size > 40 && mask(str, font, size).width > width
    size
  end

  def paint(img, m, x, y, color)
    m.embed(x, y, img.width, img.height).ifthenelse(color, img, blend: true)
  end
end
