# frozen_string_literal: true

# Every country by its ISO code, with the name people use and its flag.
# Names come from TZInfo's country list, with the everyday names for the
# few it spells formally ("Britain (UK)" -> "United Kingdom").
module CountryNames
  EVERYDAY = {
    "GB" => "United Kingdom", "US" => "United States", "KR" => "South Korea", "KP" => "North Korea",
    "CD" => "DR Congo", "CG" => "Congo", "CI" => "Côte d'Ivoire", "RU" => "Russia", "IR" => "Iran",
    "SY" => "Syria", "LA" => "Laos", "VN" => "Vietnam", "TZ" => "Tanzania", "BO" => "Bolivia",
    "VE" => "Venezuela", "MD" => "Moldova", "TW" => "Taiwan", "BN" => "Brunei", "FM" => "Micronesia",
    "PS" => "Palestine", "VA" => "Vatican City", "MK" => "North Macedonia", "CZ" => "Czechia",
    "TR" => "Türkiye", "SZ" => "Eswatini", "CV" => "Cabo Verde", "MM" => "Myanmar"
  }.freeze

  module_function

  def all
    @all ||= TZInfo::Country.all.to_h { |c| [ c.code, EVERYDAY.fetch(c.code, c.name.sub(/\s*\(.*\)\z/, "")) ] }
                            .sort_by { |_, name| I18n.transliterate(name) }.to_h.freeze
  end

  # Names said with "the": "people from the United States".
  WITH_THE = %w[US GB AE NL PH BS GM CD CG CF DO KY MV MH SB].freeze

  def name(code) = all[code.to_s.upcase]
  def in_sentence(code) = (WITH_THE.include?(code.to_s.upcase) ? "the #{name(code)}" : name(code))
  def valid?(code) = all.key?(code.to_s.upcase)

  # Roughly where a country is on a map, [latitude, longitude], for the People
  # globe: the middle of its time zone cities (TZInfo), so no extra data file.
  def point(code)
    zones = TZInfo::Country.get(code.to_s.upcase).zone_info
    return nil if zones.empty?

    middle = zones.size / 2
    [ zones.map { |z| z.latitude.to_f }.sort[middle].round(2), zones.map { |z| z.longitude.to_f }.sort[middle].round(2) ]
  rescue TZInfo::InvalidCountryCode
    nil
  end

  # "Australia", "united states", "UK" -> the code (nil when it isn't a country).
  def code_for(text)
    key = I18n.transliterate(text.to_s).strip.downcase
    return if key.blank?

    City::COUNTRY_ALIASES[key] || by_name[key] || TZInfo::Country.all.find { |c| I18n.transliterate(c.name).downcase == key }&.code
  end

  def by_name
    @by_name ||= all.to_h { |code, name| [ I18n.transliterate(name).downcase, code ] }.freeze
  end

  # Regional-indicator letters: "US" -> 🇺🇸.
  def flag(code)
    code = code.to_s.upcase
    return unless code.match?(/\A[A-Z]{2}\z/)

    code.chars.map { |c| (c.ord + 0x1F1A5).chr(Encoding::UTF_8) }.join
  end
end
