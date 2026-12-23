# frozen_string_literal: true

# Christmas on Brethreign: the logo dresses up as the season goes on.
#   30 Nov – 19 Dec :hat        a Santa hat on the B (from the eve of December)
#   20–24 December  :suit       hat plus the suit: red B, black belt, gold buckle, fur trim
#   25 December     :christmas  the whole logo in Christmas red, hat and suit on
#   26 December     :hat        back to the hat for Boxing Day
#   from 27 December nothing: the season is put away before the New Year
# Dates are Lagos dates. Admins can preview a stage with ?xmas=hat|suit|christmas|off.
module ChristmasHelper
  STAGES = %i[hat suit christmas].freeze
  RED = "#c8102e"
  # The solid B of the logo (shared/_logo), in the logo's own units (the mark is about 87 × 130).
  B_PATH = "M45.17,64.82c-.2.07-.39.13-.61.2,1.02.17,2,.37,2.94.61,1.54.35,2.98.74,4.31,1.18,4.11,1.31,7.29,2.87,9.62,4.68,1.7,1.31,3.02,2.65,3.98,4.05.37.52.7,1.07.96,1.61.96,1.96,1.44,3.92,1.44,5.83,0,3.44-1,6.68-3.05,9.73-2.07,3.05-4.74,5.74-8.07,8.07-3.33,2.31-6.94,4.16-10.81,5.53-.61.22-1.22.41-1.83.59-3.24.96-6.37,1.46-9.4,1.46-.83,0-1.61-.06-2.39-.24-2.26-.41-4.33-1.46-6.22-3.13-2.52-2.24-4.66-5.29-6.44-9.14-1.61-3.48-2.85-7.44-3.74-11.88-.09-.44-.17-.89-.26-1.35-.93-4.96-1.39-10.14-1.39-15.49,0-.76,0-1.5.02-2.22v-.15c.02-2.31.09-4.48.22-6.55.15-2.72.41-5.42.76-8.03.22-1.46.44-2.96.67-4.55.89-4.42,2.13-8.35,3.72-11.81,1.78-3.85,3.92-6.9,6.44-9.14.02-.02.04-.03.06-.05,2.52-2.18,5.9-3.15,9.23-2.9,2.56.19,5.06.48,7.47.84.44.06.85.13,1.26.2,5.11.83,9.6,2.11,13.49,3.79,4.2,1.81,7.48,4.11,9.86,6.96,2.35,2.85,3.55,6.27,3.55,10.29,0,2.37-1.04,4.98-3.13,7.75-.65.87-1.46,1.74-2.39,2.57-2.07,1.91-4.81,3.79-8.25,5.66-2.7,1.46-5.92,2.87-9.66,4.24-.74.26-1.52.54-2.33.83Z"
  # The B's units inside the 261.9 × 400 logomark.
  MARK_SCALE = 3.077

  def self.stage_on(date)
    return :hat if date.month == 11 && date.day == 30 # Santa came early
    return unless date.month == 12

    case date.day
    when 1..19 then :hat
    when 20..24 then :suit
    when 25 then :christmas
    when 26 then :hat
    end
  end

  def christmas_stage
    return @christmas_stage if defined?(@christmas_stage)

    preview = params[:xmas].to_s if respond_to?(:params) && params[:xmas].present? && respond_to?(:current_user) && current_user&.admin?
    @christmas_stage =
      if preview
        preview == "off" ? nil : STAGES.find { |s| s.to_s == preview }
      else
        ChristmasHelper.stage_on(Time.current.in_time_zone("Africa/Lagos").to_date)
      end
  end

  # The seasonal line that fades in under "breathe breathe breathe".
  def christmas_splash_words
    date = Time.current.in_time_zone("Africa/Lagos").to_date
    if christmas_stage == :christmas then %w[Merry Christmas family]
    elsif date.month == 12 && date.day > 25 then [ "Joy", "to the", "world" ]
    else [ "Santa", "came", "early" ]
    end
  end

  # Red for the B from the 20th, and for the word too on Christmas Day.
  # A fill, not an inline style, so the page stays free of style attributes.
  def christmas_mark_fill = (%i[suit christmas].include?(christmas_stage) ? RED : "currentColor")
  def christmas_word_fill = (christmas_stage == :christmas ? RED : "currentColor")

  # The hat (and from the 20th the suit), drawn in the logo's units. scale: MARK_SCALE for the logomark.
  def christmas_logo_dress(scale: 1)
    stage = christmas_stage
    return "".html_safe unless stage

    clip = "brx-#{SecureRandom.hex(4)}"
    suit = if stage == :hat then "" else
      %(<defs><clipPath id="#{clip}"><path d="#{B_PATH}"/></clipPath></defs>) +
        %(<g clip-path="url(##{clip})"><rect x="0" y="86" width="90" height="9" fill="#1a1412"/>) +
        %(<rect x="27.5" y="84" width="12" height="13" rx="2" fill="none" stroke="#d4af59" stroke-width="2.6"/>) +
        %(<rect x="0" y="113" width="90" height="17" fill="#fffdf7"/>) +
        %(<circle cx="36" cy="30" r="2.6" fill="#fffdf7"/><circle cx="36" cy="47" r="2.6" fill="#fffdf7"/></g>)
    end
    hat = %(<g class="br-logo-hat" transform="translate(-10 -40) rotate(-14 46 34) scale(0.48)">) +
          %(<path d="M28 108 C38 58 78 18 138 16 C170 15 190 40 184 80 L168 110 Z" fill="#{stage == :christmas ? '#7a0c1f' : RED}"/>) +
          %(<path d="M120 22 C150 22 172 42 170 76 L160 102 C162 70 148 44 120 22Z" fill="#7a0c1f" opacity=".5"/>) +
          %(<rect x="14" y="98" width="164" height="38" rx="19" fill="#fffdf7"/>) +
          %(<circle cx="186" cy="84" r="16" fill="#fffdf7"/></g>)
    inner = suit + hat
    inner = %(<g transform="scale(#{scale})">#{inner}</g>) unless scale == 1
    inner.html_safe
  end
end
