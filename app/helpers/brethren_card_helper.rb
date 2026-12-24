# frozen_string_literal: true

# The Brethren Card's drawing: the silk fold behind each layout. Colours come
# from the palette's CSS custom properties (card_v2.css), so the SVG carries
# classes only. Each card gets its own gradient ids (several cards can share a
# page: front and back, the layout previews).
module BrethrenCardHelper
  RIBBON_OPACITY = [ 0.55, 0.9, 0.4, 1, 0.6, 0.8, 0.45 ].freeze
  # The words sit on the light end: the gradient stays the palette's lightest
  # colour this far across (or down) before the mid colours start, so the
  # headline never lands on a saturated or dark band (contrast is checked
  # against that light colour).
  TEXT_ZONE = 0.52

  # kind: :wide (light end left, dark curtain from the right), :deep (mostly
  # dark, for the wide back), :tall (dark fold rolling across the bottom).
  def card_silk(kind = :wide)
    n = SecureRandom.alphanumeric(6)
    tall = kind == :tall
    w, h = tall ? [ 1000, 1000 ] : [ 1000, 600 ]
    x2, y2 = tall ? [ 0, 1 ] : [ 1, 0 ]
    edge = case kind
    when :deep then "M330,-10 C230,170 420,390 250,610"
    when :tall then "M-10,640 C260,560 560,740 1010,610"
    else "M790,-10 C690,170 870,390 700,610"
    end
    curtain = tall ? "#{edge} L1010,1010 L-10,1010 Z" : "#{edge} L1010,610 L1010,-10 Z"
    ribbons = RIBBON_OPACITY.each_with_index.map do |o, i|
      if tall
        y = 380 + i * 48
        %(<path opacity="#{o}" fill="url(#s#{n})" d="M-20,#{y} C270,#{y + 70} 630,#{y - 60} 1020,#{y + 30} L1020,#{y + 66} C630,#{y - 24} 270,#{y + 106} -20,#{y + 36} Z"/>)
      else
        x = 430 + i * 52
        %(<path opacity="#{o}" fill="url(#s#{n})" d="M#{x},-20 C#{x + 90},160 #{x - 70},380 #{x + 40},620 L#{x + 78},620 C#{x - 30},380 #{x + 130},160 #{x + 44},-20 Z"/>)
      end
    end.join
    base = kind == :deep ? %(<rect width="#{w}" height="#{h}" class="bc-fill-night"/>) : %(<rect width="#{w}" height="#{h}" fill="url(#b#{n})"/>)

    <<~SVG.html_safe # rubocop:disable Rails/OutputSafety -- built from fixed numbers and a random id only
      <svg class="bc-silk" viewBox="0 0 #{w} #{h}" preserveAspectRatio="none" aria-hidden="true" focusable="false">
        <defs>
          <linearGradient id="b#{n}" x1="0" y1="0" x2="#{x2}" y2="#{y2}"><stop offset="0" class="bc-s0"/><stop offset="#{TEXT_ZONE}" class="bc-s0"/><stop offset=".74" class="bc-s1"/><stop offset=".9" class="bc-s2"/><stop offset="1" class="bc-s3"/></linearGradient>
          <linearGradient id="s#{n}" x1="0" x2="1"><stop offset="0" class="bc-sheen-0"/><stop offset=".5" class="bc-sheen-1"/><stop offset="1" class="bc-sheen-0"/></linearGradient>
          <linearGradient id="c#{n}" x1="0" y1="0" x2="#{x2}" y2="#{y2}"><stop offset="0" class="bc-s-deep"/><stop offset=".35" class="bc-s3"/><stop offset="1" class="bc-s3"/></linearGradient>
        </defs>
        #{base}
        <g class="bc-drift">#{ribbons}</g>
        <path class="bc-curtain bc-curtain--#{tall ? 'bottom' : 'right'}" fill="url(#c#{n})" d="#{curtain}"/>
        <path class="bc-edge" d="#{edge}" fill="none" vector-effect="non-scaling-stroke"/>
      </svg>
    SVG
  end

  # "Ada Mensah" → "Ada <em>Mensah</em>": the italic last word of the film style.
  def card_name_html(name)
    parts = name.to_s.strip.split(/\s+/)
    return h(parts.first.to_s) if parts.size < 2

    safe_join([ parts[0..-2].join(" "), " ", tag.em(parts.last) ])
  end

  # The church line, the city, the open-to badge: what a card can show.
  def card_assembly(profile) = (profile&.assembly.presence if profile&.card_show_assembly?)
end
