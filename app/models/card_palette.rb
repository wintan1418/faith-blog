# frozen_string_literal: true

# The Brethren Card palettes: four film-style colours each (light, mid, deep,
# night), plus text colours picked by a contrast check so no palette can hide
# a name. Text on the light end is checked against its darkest spot ("paper"),
# text on the dark fold against its lightest spot ("deep"); each colour steps
# towards black or white until it reaches 4.5:1 (WCAG AA for normal text).
#
# The CSS for each palette (card_v2.css, .bc--<id>) carries the same values;
# test/models/card_palette_test.rb keeps the two in step.
class CardPalette
  Palette = Struct.new(:id, :name, :colours, keyword_init: true) do
    def tokens = @tokens ||= CardPalette.tokens_for(colours)
  end

  ALL = [
    Palette.new(id: "evergreen", name: "Brethreign evergreen", colours: %w[#EEF6F1 #6FCFA6 #1D5A43 #0A1512]),
    Palette.new(id: "dawn", name: "Rose dawn", colours: %w[#F8F2EC #D6A4A8 #5E758E #171C24]),
    Palette.new(id: "frost", name: "Nordic frost", colours: %w[#EFF4F6 #9CB8C6 #33585E #0D171C]),
    Palette.new(id: "night", name: "City night", colours: %w[#F4E6D2 #E59654 #1F6E6A #0A1114]),
    Palette.new(id: "haze", name: "Coast haze", colours: %w[#FCE3C4 #E08266 #6A587B #181722]),
    Palette.new(id: "harbour", name: "Harbour red", colours: %w[#F7DFC2 #B23532 #265952 #120A0A]),
    Palette.new(id: "desert", name: "Desert gold", colours: %w[#FAF0DC #E2AF6F #9E5B34 #1A130F]),
    Palette.new(id: "ocean", name: "Deep ocean", colours: %w[#EAF3F5 #78B0BE #244A73 #07111F]),
    Palette.new(id: "silver", name: "Silver print", colours: %w[#F4F3EE #BAB8B1 #545558 #0D0E10]),
    Palette.new(id: "terracotta", name: "Terracotta", colours: %w[#FAF1E1 #D97B54 #5E6B47 #1C1612]),
    Palette.new(id: "glow", name: "Evening glow", colours: %w[#F2EDF6 #D4789E #3A589C #0C1020])
  ].freeze

  IDS = ALL.map(&:id).freeze
  DEFAULT = "evergreen"
  # The four colours members had before the redesign.
  LEGACY = { "mint" => "evergreen", "midnight" => "ocean", "gold" => "desert", "light" => "silver" }.freeze
  TARGET = 4.5

  def self.find(id) = ALL.find { |p| p.id == id.to_s } || ALL.first

  def self.tokens_for(colours)
    c0, c1, c2, c3 = colours
    paper = mix(c0, c1, 0.55)
    deep = mix(c3, c2, 0.35)
    {
      c0: c0, c1: c1, c2: c2, c3: c3, paper: paper, deep: deep,
      k: guard(c3, paper, "#000000"),
      km: guard(mix(c3, c2, 0.45), paper, "#000000"),
      l: guard(c0, deep, "#FFFFFF"),
      lm: guard(mix(c0, c1, 0.45), deep, "#FFFFFF"),
      lbl: guard(mix(c0, c1, 0.6), c3, "#FFFFFF")
    }
  end

  def self.rgb(hex) = [ 1, 3, 5 ].map { |i| hex[i, 2].to_i(16) }
  def self.hex(rgb) = "#" + rgb.map { |v| v.round.clamp(0, 255).to_s(16).rjust(2, "0") }.join.upcase

  def self.mix(a, b, t)
    x = rgb(a)
    y = rgb(b)
    hex(x.each_with_index.map { |v, i| v + (y[i] - v) * t })
  end

  def self.luminance(hex)
    r, g, b = rgb(hex).map do |v|
      v /= 255.0
      v <= 0.03928 ? v / 12.92 : ((v + 0.055) / 1.055)**2.4
    end
    0.2126 * r + 0.7152 * g + 0.0722 * b
  end

  def self.contrast(a, b)
    hi, lo = [ luminance(a), luminance(b) ].minmax.reverse
    (hi + 0.05) / (lo + 0.05)
  end

  def self.guard(fg, bg, toward)
    0.step(1.0, 0.05) do |t|
      colour = mix(fg, toward, t)
      return colour if contrast(colour, bg) >= TARGET
    end
    toward
  end
end
