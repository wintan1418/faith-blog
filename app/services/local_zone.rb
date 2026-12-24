# frozen_string_literal: true

# Works out a member's time zone, or nil when we can't be sure.
#
# 1. The zone their device reported (browser Intl, also inside the apps).
# 2. Their city, for countries with more than one zone, when the state or
#    province sits wholly in one zone (or the city is well clear of the line,
#    or the state is all one zone apart from a known corner).
# 3. Their country (confirmed, then sign-in country) when it has one zone.
#
# Countries such as Brazil, Mexico, Russia and Indonesia show nothing rather
# than guess wrong.
module LocalZone
  # GeoNames admin1 codes. Only states and provinces wholly in one zone.
  REGION_ZONES = {
    "US" => {
      "AL" => "America/Chicago", "AR" => "America/Chicago", "AZ" => "America/Phoenix",
      "CA" => "America/Los_Angeles", "CO" => "America/Denver", "CT" => "America/New_York",
      "DC" => "America/New_York", "DE" => "America/New_York", "GA" => "America/New_York",
      "HI" => "Pacific/Honolulu", "IA" => "America/Chicago", "IL" => "America/Chicago",
      "LA" => "America/Chicago", "MA" => "America/New_York", "MD" => "America/New_York",
      "ME" => "America/New_York", "MN" => "America/Chicago", "MO" => "America/Chicago",
      "MS" => "America/Chicago", "MT" => "America/Denver", "NC" => "America/New_York",
      "NH" => "America/New_York", "NJ" => "America/New_York", "NM" => "America/Denver",
      "NY" => "America/New_York", "OH" => "America/New_York", "OK" => "America/Chicago",
      "PA" => "America/New_York", "RI" => "America/New_York", "SC" => "America/New_York",
      "UT" => "America/Denver", "VA" => "America/New_York", "VT" => "America/New_York",
      "WA" => "America/Los_Angeles", "WI" => "America/Chicago", "WV" => "America/New_York",
      "WY" => "America/Denver", "AK" => "America/Anchorage"
    },
    "CA" => {
      "01" => "America/Edmonton", "02" => "America/Vancouver", "03" => "America/Winnipeg",
      "04" => "America/Moncton", "05" => "America/St_Johns", "07" => "America/Halifax",
      "09" => "America/Halifax", "11" => "America/Regina", "12" => "America/Whitehorse"
    },
    "AU" => {
      "01" => "Australia/Sydney", "02" => "Australia/Sydney", "03" => "Australia/Darwin",
      "04" => "Australia/Brisbane", "05" => "Australia/Adelaide", "06" => "Australia/Hobart",
      "07" => "Australia/Melbourne", "08" => "Australia/Perth"
    }
  }.freeze

  # States split by a north-south line: [longitude of the line, zone west, zone east].
  # A city within MARGIN degrees of the line shows nothing.
  SPLIT_REGIONS = {
    "US" => {
      "TX" => [ -104.9, "America/Denver", "America/Chicago" ],
      "FL" => [ -85.0, "America/Chicago", "America/New_York" ],
      "TN" => [ -85.3, "America/Chicago", "America/New_York" ],
      "KY" => [ -86.0, "America/Chicago", "America/New_York" ],
      "KS" => [ -101.5, "America/Denver", "America/Chicago" ],
      "NE" => [ -101.0, "America/Denver", "America/Chicago" ],
      "OR" => [ -117.3, "America/Boise", "America/Los_Angeles" ]
    }
  }.freeze
  MARGIN = 0.6

  # States mostly in one zone with a few far-corner counties in another:
  # [main zone, other zone, test for the corner (lat, lng)].
  CORNER_REGIONS = {
    "US" => {
      # Gary and the Chicago suburbs (north-west), Evansville (south-west).
      "IN" => [ "America/Indiana/Indianapolis", "America/Chicago", ->(lat, lng) { lng < -87.0 && (lat > 41.0 || lat < 38.5) } ],
      # The western Upper Peninsula, next to Wisconsin.
      "MI" => [ "America/Detroit", "America/Menominee", ->(lat, lng) { lng < -87.6 && lat > 45.0 } ]
    }
  }.freeze

  # Countries with a few small outlying zones where nearly everyone keeps one
  # clock: we use that clock (Canary Islands, Azores, Galapagos aside).
  MAIN_ZONES = {
    "DE" => "Europe/Berlin", "ES" => "Europe/Madrid", "PT" => "Europe/Lisbon",
    "EC" => "America/Guayaquil", "NZ" => "Pacific/Auckland", "CL" => "America/Santiago",
    "UA" => "Europe/Kyiv", "MY" => "Asia/Kuala_Lumpur", "CN" => "Asia/Shanghai",
    "AR" => "America/Argentina/Buenos_Aires", "DK" => "Europe/Copenhagen", "FR" => "Europe/Paris",
    "NL" => "Europe/Amsterdam", "UZ" => "Asia/Tashkent", "KZ" => "Asia/Almaty"
  }.freeze

  NAMES = TZInfo::Timezone.all_identifiers.to_set.freeze

  module_function

  # The zone for this member, as an ActiveSupport::TimeZone, or nil.
  def for(user)
    return unless user

    name = user.time_zone.presence || from_city(user.profile&.city) || from_country(user.profile) ||
           from_sign_in(user)
    find(name)
  end

  def find(name)
    ActiveSupport::TimeZone[name.to_s] if valid?(name)
  end

  def valid?(name) = name.present? && NAMES.include?(name.to_s)

  def from_city(city)
    return unless city

    REGION_ZONES.dig(city.country_code, city.admin1_code) || split_zone(city) || corner_zone(city)
  end

  def corner_zone(city)
    main, other, corner = CORNER_REGIONS.dig(city.country_code, city.admin1_code)
    return unless main

    corner.call(city.lat.to_f, city.lng.to_f) ? other : main
  end

  def split_zone(city)
    line, west, east = SPLIT_REGIONS.dig(city.country_code, city.admin1_code)
    return unless line
    return if (city.lng - line).abs < MARGIN

    city.lng < line ? west : east
  end

  def from_country(profile)
    return unless profile

    code = profile.country_code.presence || profile.signin_country.presence
    single_zone(code)
  end

  # The country of the member's latest sign-in ("Nigeria"), when the profile
  # has none: the security log keeps where each device signed in from.
  def from_sign_in(user)
    return unless user.respond_to?(:user_devices)

    place = user.user_devices.where.not(location: [ nil, "" ]).order(updated_at: :desc).pick(:location)
    single_zone(CountryNames.code_for(place.to_s.split(",").last.to_s.strip))
  end

  def single_zone(code)
    return if code.blank?

    code = code.to_s.upcase
    return MAIN_ZONES[code] if MAIN_ZONES.key?(code)

    zones = TZInfo::Country.get(code).zone_identifiers
    zones.first if zones.size == 1
  rescue TZInfo::InvalidCountryCode
    nil
  end
end
