# frozen_string_literal: true

# "Breathers around you" and where members live.
module AroundHelper
  COUNTRY_SHORT = { "US" => "USA", "GB" => "UK", "AE" => "UAE", "CD" => "DR Congo" }.freeze

  CITY_VISIBILITY_CHOICES = [
    [ "everyone", "Everyone on Brethreign" ],
    [ "connections", "Only my connections" ],
    [ "only_me", "Only me" ]
  ].freeze

  # The member's location text, if this viewer may see it (their city visibility).
  # Where the member lives, with their flag, for this viewer: "🇺🇸 Atlanta,
  # Georgia, United States", or just "🇺🇸 United States" without a city.
  def visible_location(profile)
    return unless profile

    viewer = current_user if user_signed_in?
    return unless profile.city_visible_to?(viewer) || profile.country_visible_to?(viewer)

    place = profile.location.presence || profile.country_name
    [ CountryNames.flag(profile.country_code), place ].compact.join(" ").presence
  end

  # The short form for cards and people rows: town and country, with the flag.
  # "🇳🇬 Ondo, Nigeria", "🇺🇸 Atlanta, United States", "🇦🇺 Australia".
  # Same privacy as visible_location.
  def visible_place(profile)
    return unless profile

    viewer = current_user if user_signed_in?
    return unless profile.city_visible_to?(viewer) || profile.country_visible_to?(viewer)

    [ CountryNames.flag(profile.country_code), place_short(profile) ].compact.join(" ").presence
  end

  def place_short(profile)
    parts = profile.location.to_s.split(",").map(&:strip).compact_blank
    country = profile.country_name || (parts.last if parts.size > 1)
    town = parts.first
    [ town, country ].compact_blank.uniq { |p| p.downcase }.join(", ").presence
  end

  # "Houston, Texas · United States"
  def around_city_line(city)
    [ [ city.name, city.region ].compact.join(", "), city.country_name ].join(" · ")
  end

  def around_country_short(city) = COUNTRY_SHORT.fetch(city.country_code, city.country_name)

  # The country to favour in the city picker (Cloudflare's guess from the IP).
  def city_picker_country_hint
    request.headers["CF-IPCountry"].to_s.upcase[/\A[A-Z]{2}\z/]
  end

  # The chip that says where and how far: "Same city", "near Akure", "Owo · ~40 km",
  # "Ondo State" (too few in their town to name it), "Lagos · Same country".
  def around_distance_chip(person)
    return "Same city" if person.same_city
    # Folded into the wider area: just the region (the section already says how far).
    return person.where if person.bucket == :same_city || person.folded

    "#{person.where} · #{person.distance_label}"
  end

  # The viewer's city as Breathers around you names it (a small town → its big city).
  def around_place_name(city) = @around&.my_place&.city&.name || city.name

  # Three ways to start, for the Say hello sheet.
  def around_hello_lines(person, my_city, rooms)
    first = person.user.display_name
    where = person.area
    opener = person.bucket == :same_city ? "Hi #{first}! I saw you're around #{where} too." : "Hi #{first}! I saw you're close by, around #{where}."
    third = if (industry = person.user.profile&.industry.presence) && industry == current_user.profile&.industry
              "Hi! We're both in #{industry}. Fancy a chat sometime?"
    elsif visible_open_to(person.user).include?("mentoring")
              "Hi! I saw you're open to mentoring. Could I ask you a few questions sometime?"
    elsif rooms.present?
              "Hi! We're both in #{rooms.first}. Great to find you nearby."
    else
              "Hi! Great to find a brother or sister nearby. How long have you been around #{where}?"
    end
    [ "#{opener} Would love to connect.", "Hello! Do you know a good fellowship around #{around_place_name(my_city)}?", third ]
  end
end
