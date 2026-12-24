# frozen_string_literal: true

# The People globe: countries where members are, as dots on a small
# turning globe (users/_globe, people_globe_controller.js). No numbers,
# just "people are here"; each dot opens People from that country.
module PeopleGlobeHelper
  # Where the globe faces first (a little north of the equator).
  GLOBE_TILT = 15.0

  # [{code:, name:, lat:, lon:, x:, y:, front:}] for the countries given,
  # projected for a globe turned to face `facing_lon`. Server-side so the
  # dots are in place before the script runs (or if it never does).
  def globe_points(codes, facing_lon: 0.0)
    codes.filter_map do |code|
      lat, lon = CountryNames.point(code)
      next unless lat

      x, y, front = globe_project(lat, lon, facing_lon)
      { code: code, name: CountryNames.name(code), lat: lat, lon: lon, x: x, y: y, front: front }
    end
  end

  def globe_project(lat, lon, facing_lon, tilt = GLOBE_TILT)
    rad = Math::PI / 180
    phi, lam, phi0 = lat * rad, (lon - facing_lon) * rad, tilt * rad
    x = Math.cos(phi) * Math.sin(lam)
    y = Math.cos(phi0) * Math.sin(phi) - Math.sin(phi0) * Math.cos(phi) * Math.cos(lam)
    front = Math.sin(phi0) * Math.sin(phi) + Math.cos(phi0) * Math.cos(phi) * Math.cos(lam) > 0
    [ x.round(4), (-y).round(4), front ]
  end
end
