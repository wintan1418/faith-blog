# frozen_string_literal: true

# A member's time zone: the one their device reported or they chose (see
# LocalZone), else worked out from where they are: their profile city (the
# country's zone nearest to it), else the country of their latest visit, else
# Lagos. This keeps alerts in waking hours.
module MemberTimeZone
  DEFAULT = "Africa/Lagos"

  module_function

  def for(user)
    return user.local_zone.tzinfo.identifier if user.respond_to?(:local_zone) && user.local_zone

    city = user.profile&.city
    return nearest_zone(city.country_code, city.lat, city.lng) if city

    code = Ahoy::Visit.where(user_id: user.id).where.not(country: [ nil, "", "??" ]).order(started_at: :desc).pick(:country)
    code ? nearest_zone(code) : DEFAULT
  rescue StandardError
    DEFAULT
  end

  # The country's zone whose reference city is closest, so New York and Los
  # Angeles land in different zones. One-zone countries are simple.
  def nearest_zone(country_code, lat = nil, lng = nil)
    zones = TZInfo::Country.get(country_code.to_s.upcase).zone_info
    return DEFAULT if zones.empty?
    return zones.first.identifier if zones.one? || lat.nil? || lng.nil?

    zones.min_by { |z| ((z.latitude.to_f - lat)**2) + ((z.longitude.to_f - lng)**2) }.identifier
  rescue TZInfo::InvalidCountryCode, TZInfo::DataSourceNotFound
    DEFAULT
  end
end
