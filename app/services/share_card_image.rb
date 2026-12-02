# frozen_string_literal: true

require "vips"

# The season's share cards as pictures for the feed (1080x1350), drawn on the
# server so a #31DaysOfGrateful thanks or an Advent "how it went" breath shows
# the same decorated card members share to their status, not bare text.
module ShareCardImage
  W = 1080
  H = 1350
  CREAM = [ 255, 242, 214 ].freeze
  CREAM_DEEP = [ 246, 227, 189 ].freeze
  WHITE = [ 255, 253, 247 ].freeze
  INK = [ 20, 32, 27 ].freeze
  MUTED = [ 98, 112, 106 ].freeze
  EVERGREEN = [ 11, 42, 30 ].freeze
  PINE = [ 19, 74, 53 ].freeze
  GOLD = [ 212, 175, 89 ].freeze
  GOLD_DEEP = [ 138, 90, 18 ].freeze
  RED = [ 179, 18, 46 ].freeze
  SANS = "Sora"
  SERIF = "Fraunces"

  module_function

  # day: 1-31, words: what they're grateful for, days: days done so far.
  def gratitude(day:, words:, name:, username:, days: [], streak: 0)
    img = frame(CREAM, CREAM_DEEP)
    img = card(img)
    bx, by, bw, bh = 96, 96, W - 192, 560
    img = band(img, bx, by, bw, bh, seed: day.to_i)
    img = text(img, "#31DAYSOFGRATEFUL", cx: W / 2, y: by + 50, size: 30, color: GOLD, font: "#{SANS} Bold", spacing: 6)
    img = text(img, "Day #{day} <span foreground='#d4af59' size='40%' font_style='italic'>of 31</span>", cx: W / 2, y: by + 115,
               size: 170, color: WHITE, font: "#{SERIF} Bold", markup: true)
    img = dots(img, days.map(&:to_i), day.to_i, cx: W / 2, y: by + 370)

    who = name.present? && name != username ? "— #{name}  ·  @#{username}" : "— @#{username}"
    words = words.to_s.truncate(220)
    room = H - 260 - (by + bh + 120) - 60 - (streak.to_i > 1 ? 70 : 0) # between the label and the footer
    size, height = fit(words, [ 70, 62, 56, 50, 44, 40, 36 ], font: "#{SERIF} Italic", width: W - 280, max_height: room)
    block = 50 + 16 + height + 24 + 40 + (streak.to_i > 1 ? 70 : 0)
    y = by + bh + 40 + [ (H - 260 - (by + bh + 40) - block) / 2, 0 ].max
    img = text(img, "I'M GRATEFUL FOR", cx: W / 2, y: y, size: 30, color: RED, font: "#{SANS} Bold", spacing: 5)
    y += 50 + 16
    img = text(img, words, cx: W / 2, y: y, size: size, color: INK, font: "#{SERIF} Italic", width: W - 280)
    y += height + 24
    img = text(img, who, cx: W / 2, y: y, size: 30, color: MUTED, font: SANS)
    y += 40 + 20
    img = pill(img, "#{streak} days in a row", cx: W / 2, y: y, color: GOLD_DEEP, fill: [ 255, 242, 214 ]) if streak.to_i > 1
    footer(img, "Count your blessings with me", "brethreign.com/grateful")
  end

  # The Advent door card: the door, the verse and the kind act.
  def advent(day:, verse:, reference:, act:, username: nil)
    img = frame(CREAM, CREAM_DEEP)
    img = card(img)
    bx, by, bw, bh = 96, 96, W - 192, 560
    img = band(img, bx, by, bw, bh, seed: day.to_i + 7, snow: true)
    img = text(img, "ADVENT ON BRETHREIGN", cx: W / 2, y: by + 50, size: 30, color: GOLD, font: "#{SANS} Bold", spacing: 6)
    dw, dh = 250, 330
    dx, dy = (W - dw) / 2, by + 150
    img = round_rect(img, dx, dy, dw, dh, 40, RED)
    img = round_rect(img, dx + 16, dy + 16, dw - 32, dh - 32, 30, [ 199, 40, 66 ])
    img = text(img, "DOOR", cx: W / 2, y: dy + 50, size: 30, color: [ 251, 227, 176 ], font: "#{SANS} Bold", spacing: 6)
    img = text(img, day.to_s, cx: W / 2, y: dy + 95, size: 170, color: WHITE, font: "#{SERIF} Bold")

    quote = "“#{verse.to_s.truncate(200)}”"
    act = act.to_s.truncate(140)
    act_size, act_h = fit(act, [ 32, 29, 26 ], font: "#{SANS} Medium", width: W - 400, max_height: 120)
    box = 36 + 30 + act_h + 30
    room = H - 260 - (by + bh + 40) - 50 - box - 40
    vsize, vheight = fit(quote, [ 46, 42, 38, 34, 30 ], font: "#{SERIF} Italic", width: W - 280, max_height: room)
    block = vheight + 16 + 36 + 30 + box
    y = by + bh + 30 + [ (H - 250 - (by + bh + 30) - block) / 2, 0 ].max
    img = text(img, quote, cx: W / 2, y: y, size: vsize, color: INK, font: "#{SERIF} Italic", width: W - 280)
    y += vheight + 16
    img = text(img, "#{reference}  ·  KJV", cx: W / 2, y: y, size: 28, color: PINE, font: "#{SANS} Bold")
    y += 36 + 30
    img = round_rect(img, 160, y, W - 320, box, 28, [ 255, 246, 226 ])
    img = text(img, "TODAY'S KIND ACT", cx: W / 2, y: y + 22, size: 24, color: GOLD_DEEP, font: "#{SANS} Bold", spacing: 4)
    img = text(img, act, cx: W / 2, y: y + 22 + 36, size: act_size, color: INK, font: "#{SANS} Medium", width: W - 400)
    footer(img, username.present? ? "@#{username} opened today's door" : "A door a day until Christmas", "brethreign.com/advent")
  end

  # -- drawing -------------------------------------------------------------

  def frame(top, bottom)
    g = Vips::Image.xyz(W, H)[1] / H.to_f
    base = Vips::Image.black(W, H, bands: 3) + top
    (base * (g * -1 + 1) + g.bandjoin([ g, g ]) * bottom).cast(:uchar)
  end

  def card(img) = round_rect(img, 56, 56, W - 112, H - 112, 48, WHITE)

  def band(img, x, y, w, h, seed:, snow: false)
    g = Vips::Image.xyz(w, h)[1] / h.to_f
    area = (Vips::Image.black(w, h, bands: 3) + PINE) * (g * -1 + 1) + g.bandjoin([ g, g ]) * EVERGREEN
    area = area.cast(:uchar)
    mask = round_mask(w, h, 36)
    img = img.insert(mask.ifthenelse(area, img.crop(x, y, w, h)), x, y)
    rand = Random.new(seed)
    (snow ? 70 : 46).times do
      px = x + rand.rand(w)
      py = y + rand.rand((h * 0.75).to_i)
      next if px > x + w * 0.1 && px < x + w * 0.9 && py > y + 20 && py < y + h - 30
      color = snow ? WHITE : [ GOLD, WHITE, [ 60, 219, 157 ], [ 255, 138, 154 ] ][rand.rand(4)]
      img = img.draw_circle(color, px, py, 3 + rand.rand(snow ? 6 : 7), fill: true)
    end
    colors = [ RED, GOLD, [ 60, 219, 157 ] ]
    (x + 30).step(x + w - 50, 46).each_with_index { |sx, i| img = img.draw_rect(colors[i % 3], sx, y + h - 22, 22, 8, fill: true) }
    img
  end

  def dots(img, done, today, cx:, y:)
    dot, gap = 40, 14
    n = 1
    [ 16, 15 ].each_with_index do |count, row|
      x0 = cx - (count * dot + (count - 1) * gap) / 2
      count.times do |i|
        ccx = x0 + i * (dot + gap) + dot / 2
        ccy = y + row * (dot + gap) + dot / 2
        img = img.draw_circle(WHITE, ccx, ccy, dot / 2 + 7, fill: false) if n == today
        img = if done.include?(n)
          img.draw_circle(GOLD, ccx, ccy, dot / 2, fill: true)
        elsif n <= today
          img.draw_circle([ 150, 170, 160 ], ccx, ccy, dot / 2, fill: false)
        else
          img.draw_circle([ 40, 80, 62 ], ccx, ccy, dot / 2, fill: true)
        end
        n += 1
      end
    end
    img
  end

  def pill(img, label, cx:, y:, color:, fill:)
    mask = Vips::Image.text(ERB::Util.html_escape(label), font: "#{SANS} Bold 26", fontfile: BrandFonts.file_for("#{SANS} Bold"), dpi: 72)
    w = mask.width + 56
    img = round_rect(img, cx - w / 2, y, w, 52, 26, fill)
    text(img, label, cx: cx, y: y + 10, size: 26, color: color, font: "#{SANS} Bold")
  end

  def footer(img, line, url)
    img = img.draw_rect([ 230, 226, 216 ], 136, H - 220, W - 272, 2, fill: true)
    img = text(img, line, cx: W / 2, y: H - 190, size: 28, color: MUTED, font: SANS)
    img = text(img, url, cx: W / 2, y: H - 145, size: 34, color: GOLD_DEEP, font: "#{SANS} Bold")
    img.jpegsave_buffer(Q: 90, strip: true)
  end

  def round_mask(w, h, r)
    m = Vips::Image.black(w, h)
    m = m.draw_rect(255, r, 0, w - 2 * r, h, fill: true).draw_rect(255, 0, r, w, h - 2 * r, fill: true)
    [ [ r, r ], [ w - r - 1, r ], [ r, h - r - 1 ], [ w - r - 1, h - r - 1 ] ].each { |cx, cy| m = m.draw_circle(255, cx, cy, r, fill: true) }
    m
  end

  def round_rect(img, x, y, w, h, r, color)
    region = img.crop(x, y, w, h)
    img.insert(round_mask(w, h, r).ifthenelse(color, region), x, y)
  end

  # The biggest size (and its height) at which the text fits max_height.
  def fit(str, sizes, font:, width:, max_height:)
    sizes.each do |size|
      h = measure(str, size: size, font: font, width: width)
      return [ size, h ] if h <= max_height
    end
    [ sizes.last, measure(str, size: sizes.last, font: font, width: width) ]
  end

  def measure(str, size:, font:, width:)
    Vips::Image.text(ERB::Util.html_escape(str.to_s), font: "#{font} #{size}", fontfile: BrandFonts.file_for(font), dpi: 72, align: :centre, width: width).height
  end

  # Centred text (Pango), wrapped to `width` when given.
  def text(img, str, cx:, y:, size:, color:, font:, width: nil, spacing: 0, markup: false)
    body = markup ? str.to_s : ERB::Util.html_escape(str.to_s)
    body = "<span letter_spacing='#{spacing * 1024}'>#{body}</span>" if spacing.positive?
    opts = { font: "#{font} #{size}", fontfile: BrandFonts.file_for(font), dpi: 72, align: :centre }
    opts[:width] = width if width
    mask = Vips::Image.text(body, **opts)
    return img if mask.width.zero?
    x = (cx - mask.width / 2).clamp(0, W - mask.width)
    mask = mask.embed(x, y, img.width, img.height)
    mask.ifthenelse(color, img, blend: true)
  end
end
