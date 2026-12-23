# frozen_string_literal: true

require "rqrcode"

# The Brethren Card as a 1080x1350 PNG for stories, status and posts: the
# member's palette as a film backdrop, the card (in their layout's shape)
# tilted on it with the silk fold, their name and headline, and a QR code that
# opens the card. Drawn as SVG and rendered with vips (librsvg). No contact
# details, ever.
class CardShareImage
  WIDTH = 1080
  HEIGHT = 1350
  SERIF = "Fraunces, Georgia, 'DejaVu Serif', serif"
  SANS = "Sora, Inter, 'DejaVu Sans', sans-serif"

  def initialize(member, url:)
    @member = member
    @profile = member.profile
    @url = url
    @t = CardPalette.find(@profile&.card_style).tokens
    @layout = @profile&.card_layout.presence || "film"
  end

  def png
    load_svg(svg).write_to_buffer(".png", compression: 6)
  end

  def svg
    <<~SVG
      <svg xmlns="http://www.w3.org/2000/svg" width="#{WIDTH}" height="#{HEIGHT}" viewBox="0 0 #{WIDTH} #{HEIGHT}">
        <defs>
          <radialGradient id="g1" cx="0.85" cy="0.05" r="0.7"><stop offset="0" stop-color="#{t[:c1]}" stop-opacity="0.55"/><stop offset="1" stop-color="#{t[:c1]}" stop-opacity="0"/></radialGradient>
          <radialGradient id="g2" cx="0" cy="0.45" r="0.6"><stop offset="0" stop-color="#{t[:c2]}" stop-opacity="0.5"/><stop offset="1" stop-color="#{t[:c2]}" stop-opacity="0"/></radialGradient>
          <linearGradient id="base" x1="0" y1="0" x2="#{wide? ? 1 : 0}" y2="#{wide? ? 0 : 1}">
            <stop offset="0" stop-color="#{t[:c0]}"/><stop offset="0.22" stop-color="#{t[:c0]}"/><stop offset="0.64" stop-color="#{t[:c1]}"/><stop offset="0.86" stop-color="#{t[:c2]}"/><stop offset="1" stop-color="#{t[:c3]}"/>
          </linearGradient>
          <linearGradient id="sheen" x1="0" x2="1"><stop offset="0" stop-color="#fff" stop-opacity="0"/><stop offset="0.5" stop-color="#fff" stop-opacity="0.24"/><stop offset="1" stop-color="#fff" stop-opacity="0"/></linearGradient>
          <linearGradient id="curtain" x1="0" y1="0" x2="#{wide? ? 1 : 0}" y2="#{wide? ? 0 : 1}"><stop offset="0" stop-color="#{t[:deep]}"/><stop offset="0.35" stop-color="#{t[:c3]}"/><stop offset="1" stop-color="#{t[:c3]}"/></linearGradient>
          <clipPath id="cardclip"><rect x="0" y="0" width="#{card_w}" height="#{card_h}" rx="#{card_r}"/></clipPath>
          <filter id="shadow" x="-20%" y="-20%" width="140%" height="160%"><feDropShadow dx="0" dy="40" stdDeviation="40" flood-color="#000" flood-opacity="0.55"/></filter>
        </defs>
        <rect width="#{WIDTH}" height="#{HEIGHT}" fill="#{t[:c3]}"/>
        <rect width="#{WIDTH}" height="#{HEIGHT}" fill="url(#g1)"/>
        <rect width="#{WIDTH}" height="#{HEIGHT}" fill="url(#g2)"/>
        <g transform="translate(#{(WIDTH - card_w) / 2} #{card_top}) rotate(-4 #{card_w / 2} #{card_h / 2})">
          <g filter="url(#shadow)"><rect width="#{card_w}" height="#{card_h}" rx="#{card_r}" fill="#{t[:c3]}"/></g>
          <g clip-path="url(#cardclip)">
            <rect width="#{card_w}" height="#{card_h}" fill="url(#base)"/>
            #{ribbons}
            #{curtain}
            #{card_words}
          </g>
          <rect width="#{card_w}" height="#{card_h}" rx="#{card_r}" fill="none" stroke="#fff" stroke-opacity="0.28" stroke-width="2"/>
        </g>
        #{caption}
      </svg>
    SVG
  end

  private

  # Newer libvips blocks the SVG loader by default (it's "untrusted" for
  # files from outside). This SVG is ours, with every member-written word
  # escaped, so only the in-memory SVG loader is opened, and only if needed.
  def load_svg(data)
    Vips::Image.svgload_buffer(data)
  rescue Vips::Error => e
    raise unless e.message.include?("blocked")

    Vips.block("VipsForeignLoadSvgBuffer", false)
    Vips::Image.svgload_buffer(data)
  end

  attr_reader :member, :profile, :url, :t, :layout

  def wide? = layout == "film"
  def card_w = wide? ? 900 : 560
  def card_h = wide? ? 514 : 860
  def card_r = wide? ? 40 : 46
  def card_top = wide? ? 210 : 90

  def name = (member.display_name.presence || member.username).to_s
  def headline = member.professional_headline.to_s

  def esc(text) = ERB::Util.html_escape(text.to_s)

  def ribbons
    if wide?
      (0...7).map do |i|
        x = (card_w * 0.43) + i * 47
        %(<path opacity="#{[ 0.55, 0.9, 0.4, 1, 0.6, 0.8, 0.45 ][i]}" fill="url(#sheen)" d="M#{x},-20 C#{x + 80},#{card_h * 0.27} #{x - 60},#{card_h * 0.63} #{x + 36},#{card_h + 20} L#{x + 70},#{card_h + 20} C#{x - 26},#{card_h * 0.63} #{x + 116},#{card_h * 0.27} #{x + 40},-20 Z"/>)
      end.join
    else
      (0...7).map do |i|
        y = (card_h * 0.4) + i * 42
        %(<path opacity="#{[ 0.5, 0.85, 0.4, 1, 0.6, 0.8, 0.45 ][i]}" fill="url(#sheen)" d="M-20,#{y} C#{card_w * 0.27},#{y + 60} #{card_w * 0.63},#{y - 50} #{card_w + 20},#{y + 30} L#{card_w + 20},#{y + 62} C#{card_w * 0.63},#{y - 18} #{card_w * 0.27},#{y + 92} -20,#{y + 32} Z"/>)
      end.join
    end
  end

  def curtain
    if wide?
      s = "M#{card_w * 0.79},-10 C#{card_w * 0.69},#{card_h * 0.28} #{card_w * 0.87},#{card_h * 0.65} #{card_w * 0.7},#{card_h + 10}"
      %(<path fill="url(#curtain)" d="#{s} L#{card_w + 10},#{card_h + 10} L#{card_w + 10},-10 Z"/><path d="#{s}" fill="none" stroke="#fff" stroke-opacity="0.45" stroke-width="2"/>)
    else
      s = "M-10,#{card_h * 0.7} C#{card_w * 0.26},#{card_h * 0.63} #{card_w * 0.56},#{card_h * 0.8} #{card_w + 10},#{card_h * 0.68}"
      %(<path fill="url(#curtain)" d="#{s} L#{card_w + 10},#{card_h + 10} L-10,#{card_h + 10} Z"/><path d="#{s}" fill="none" stroke="#fff" stroke-opacity="0.45" stroke-width="2"/>)
    end
  end

  def card_words
    if wide?
      <<~SVG
        <text x="62" y="80" font-family="#{SANS}" font-size="26" font-weight="700" fill="#{t[:km]}">Brethren card</text>
        #{lines(name, 18).first(2).each_with_index.map { |l, i| %(<text x="60" y="#{210 + i * 68}" font-family="#{SERIF}" font-size="64" fill="#{t[:k]}">#{esc(l)}</text>) }.join}
        #{lines(headline, 30).first(2).each_with_index.map { |l, i| %(<text x="62" y="#{360 + i * 36}" font-family="#{SANS}" font-size="26" font-weight="600" fill="#{t[:km]}">#{esc(l)}</text>) }.join}
        <circle cx="#{card_w - 120}" cy="120" r="64" fill="#{t[:c0]}"/>
        <text x="#{card_w - 120}" y="142" text-anchor="middle" font-family="#{SERIF}" font-size="60" fill="#{t[:c3]}">#{esc(name[0].to_s.upcase)}</text>
        <text x="#{card_w - 56}" y="#{card_h - 56}" text-anchor="end" font-family="#{SANS}" font-size="24" font-weight="700" fill="#{t[:l]}">/in/#{esc(member.username)}</text>
      SVG
    else
      cx = card_w / 2
      <<~SVG
        <circle cx="#{cx}" cy="190" r="92" fill="#{t[:c3]}"/>
        <text x="#{cx}" y="222" text-anchor="middle" font-family="#{SERIF}" font-size="86" fill="#{t[:c0]}">#{esc(name[0].to_s.upcase)}</text>
        #{lines(name, 14).first(2).each_with_index.map { |l, i| %(<text x="#{cx}" y="#{370 + i * 66}" text-anchor="middle" font-family="#{SERIF}" font-size="62" fill="#{t[:k]}">#{esc(l)}</text>) }.join}
        #{lines(headline, 28).first(2).each_with_index.map { |l, i| %(<text x="#{cx}" y="#{480 + i * 34}" text-anchor="middle" font-family="#{SANS}" font-size="25" font-weight="600" fill="#{t[:km]}">#{esc(l)}</text>) }.join}
        <text x="44" y="#{card_h - 52}" font-family="#{SANS}" font-size="26" font-weight="700" fill="#{t[:l]}">/in/#{esc(member.username)}</text>
      SVG
    end
  end

  def caption
    y = HEIGHT - 300
    <<~SVG
      <text x="80" y="#{y + 70}" font-family="#{SERIF}" font-size="70" fill="#{t[:l]}">Scan to <tspan font-style="italic">connect</tspan></text>
      <text x="82" y="#{y + 130}" font-family="#{SANS}" font-size="30" font-weight="600" fill="#{t[:lm]}">brethreign.com/in/#{esc(member.username)}</text>
      <text x="82" y="#{y + 200}" font-family="#{SANS}" font-size="32" font-weight="800" fill="#{t[:l]}">Brethreign</text>
      <rect x="#{WIDTH - 300}" y="#{y}" width="220" height="220" rx="24" fill="#fff"/>
      <g transform="translate(#{WIDTH - 286} #{y + 14}) scale(#{192.0 / qr_size})">#{qr_paths}</g>
    SVG
  end

  def qr = @qr ||= RQRCode::QRCode.new(url, level: :m)
  def qr_size = qr.modules.size

  def qr_paths
    d = +""
    qr.modules.each_with_index do |row, y|
      row.each_with_index { |dark, x| d << "M#{x},#{y}h1v1h-1z" if dark }
    end
    %(<path d="#{d}" fill="#0b1110" shape-rendering="crispEdges"/>)
  end

  # Wraps text into lines of at most `width` characters.
  def lines(text, width)
    text.to_s.squish.split.each_with_object([ +"" ]) do |word, out|
      if out.last.empty? then out.last << word
      elsif out.last.size + word.size + 1 <= width then out.last << " " << word
      else out << word.dup
      end
    end.reject(&:empty?)
  end
end
