# frozen_string_literal: true

# Illustrated empty states: a small, soft illustration for screens with
# nothing in them yet (inbox, saved, rooms, notifications, people search,
# the feed). Drawn here as inline SVG so they need no image files, follow
# light and dark mode (colours come from empty_states.css) and stay sharp.
#
# Used through the shared/empty_state partial; empty_state_art(:plane) etc.
# draws just the picture.
module EmptyStateHelper
  ARTS = %i[plane bookmark window bell search breath].freeze

  def empty_state_art(art)
    art = art.to_sym
    art = :breath unless ARTS.include?(art)
    gradient = "es-g-#{art}"
    body = send("empty_state_#{art}_svg", "url(##{gradient})")

    # The markup below is fixed (no user input), so it is safe to mark as such.
    <<~SVG.html_safe # rubocop:disable Rails/OutputSafety
      <svg class="es-art es-art--#{art}" viewBox="0 0 160 120" role="presentation" aria-hidden="true" focusable="false">
        <defs>
          <linearGradient id="#{gradient}" x1="0" y1="0" x2="1" y2="1">
            <stop offset="0" class="es-stop-a"/>
            <stop offset="1" class="es-stop-b"/>
          </linearGradient>
        </defs>
        <circle class="es-disc" cx="80" cy="60" r="52"/>
        <ellipse class="es-shadow" cx="80" cy="108" rx="34" ry="4.5"/>
        <g class="es-float">#{body}</g>
      </svg>
    SVG
  end

  private

  # Inbox: a paper plane on its way, with a dotted trail.
  def empty_state_plane_svg(fill)
    <<~SVG
      <path class="es-trail" d="M20 96 C 34 80, 50 98, 62 84 S 78 70, 70 66"/>
      <path fill="#{fill}" d="M34 60 L132 22 L80 72 Z"/>
      <path class="es-shade" d="M80 72 L132 22 L96 100 Z"/>
      <path class="es-deep" d="M80 72 L96 100 L74 84 Z"/>
      <path class="es-hi-line" d="M80 72 L132 22"/>
    SVG
  end

  # Saved: a bookmark ribbon.
  def empty_state_bookmark_svg(fill)
    <<~SVG
      <path fill="#{fill}" d="M58 18 h44 a7 7 0 0 1 7 7 v77 l-29 -19 l-29 19 v-77 a7 7 0 0 1 7 -7 z"/>
      <rect class="es-hi" x="63" y="25" width="6" height="52" rx="3"/>
      <path class="es-spark" d="M122 30 l2.5 6 l6 2.5 l-6 2.5 l-2.5 6 l-2.5 -6 l-6 -2.5 l6 -2.5 z"/>
      <circle class="es-spark" cx="38" cy="44" r="3"/>
    SVG
  end

  # Rooms: a lit window, someone's in.
  def empty_state_window_svg(fill)
    <<~SVG
      <circle class="es-halo" cx="80" cy="56" r="40"/>
      <rect fill="#{fill}" x="48" y="20" width="64" height="72" rx="12"/>
      <rect class="es-warm" x="56" y="28" width="22" height="26" rx="5"/>
      <rect class="es-warm" x="82" y="28" width="22" height="26" rx="5"/>
      <rect class="es-warm" x="56" y="58" width="22" height="26" rx="5"/>
      <rect class="es-warm" x="82" y="58" width="22" height="26" rx="5"/>
      <rect class="es-shade" x="42" y="90" width="76" height="9" rx="4.5"/>
    SVG
  end

  # Notifications: a bell, quiet for now.
  def empty_state_bell_svg(fill)
    <<~SVG
      <circle class="es-deep" cx="80" cy="20" r="5"/>
      <path fill="#{fill}" d="M80 22 c-19 0 -31 15 -31 33 v18 l-9 11 h80 l-9 -11 v-18 c0 -18 -12 -33 -31 -33 z"/>
      <path class="es-hi" d="M60 52 c0 -10 6 -18 14 -21 c-4 5 -6 12 -6 21 v18 h-8 z"/>
      <circle class="es-spark" cx="80" cy="94" r="7"/>
      <path class="es-spark" d="M124 32 l2 5 l5 2 l-5 2 l-2 5 l-2 -5 l-5 -2 l5 -2 z"/>
    SVG
  end

  # People search: a magnifier over two friendly faces.
  def empty_state_search_svg(fill)
    <<~SVG
      <circle class="es-soft" cx="56" cy="50" r="11"/>
      <path class="es-soft" d="M36 84 c0 -12 9 -20 20 -20 s20 8 20 20 z"/>
      <circle class="es-soft" cx="84" cy="44" r="9"/>
      <path class="es-soft" d="M68 76 c0 -10 7 -17 16 -17 s16 7 16 17 z"/>
      <circle class="es-lens" cx="92" cy="58" r="24"/>
      <circle cx="92" cy="58" r="24" fill="none" stroke="#{fill}" stroke-width="9"/>
      <path class="es-handle" d="M110 76 L128 94"/>
    SVG
  end

  # Feed: a speech bubble with a small leaf, a breath waiting to be shared.
  def empty_state_breath_svg(fill)
    <<~SVG
      <path fill="#{fill}" d="M38 24 h84 a13 13 0 0 1 13 13 v36 a13 13 0 0 1 -13 13 h-48 l-20 15 v-15 h-16 a13 13 0 0 1 -13 -13 v-36 a13 13 0 0 1 13 -13 z"/>
      <path class="es-hi" d="M66 66 c0 -16 12 -26 30 -26 c0 16 -12 26 -30 26 z"/>
      <path class="es-hi-line" d="M66 66 c6 -8 14 -14 24 -18"/>
      <path class="es-spark" d="M132 18 l2 5 l5 2 l-5 2 l-2 5 l-2 -5 l-5 -2 l5 -2 z"/>
    SVG
  end
end
