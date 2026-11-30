# frozen_string_literal: true

module Bots
  # The Movie Database (themoviedb.org): film and series facts, posters and
  # where to watch, for Brethreign Screen. Read-only. Needs TMDB_READ_TOKEN
  # (the v4 "API Read Access Token") or TMDB_API_KEY (v3) in the environment.
  # TMDB's terms ask apps to credit them; the Screen tab says "Film data from TMDB".
  module Tmdb
    API = "https://api.themoviedb.org/3"
    IMAGES = "https://image.tmdb.org/t/p/w342"
    SITE = "https://www.themoviedb.org"
    # Where-to-watch is shown for the first of these that has a subscription service.
    REGIONS = %w[NG US GB].freeze

    Title = Data.define(:tmdb_id, :kind, :title, :year, :overview, :poster_url, :rating, :by, :where,
                        :genres, :url, :adult)

    module_function

    def configured? = token.present? || api_key.present?

    def token = ENV["TMDB_READ_TOKEN"].presence || Rails.application.credentials.dig(:tmdb, :read_token)
    def api_key = ENV["TMDB_API_KEY"].presence || Rails.application.credentials.dig(:tmdb, :api_key)

    # kind: "movie" or "tv". Returns [[id, kind], ...]
    def trending(kind, window: "week")
      get("/trending/#{kind}/#{window}").fetch("results", []).reject { |r| r["adult"] }.map { |r| [ r["id"], kind ] }
    end

    # Well-rated family and drama titles, for picks that aren't just this week's hits.
    def discover(kind, genres:, page: 1)
      get("/discover/#{kind}", { with_genres: genres, sort_by: "vote_average.desc", "vote_count.gte" => 500, page: page, include_adult: false })
        .fetch("results", []).map { |r| [ r["id"], kind ] }
    end

    # Best match for a name, e.g. ("The Six Triple Eight", "movie", year: 2024).
    def search(name, kind, year: nil)
      params = { query: name, include_adult: false }
      params[kind == "movie" ? :year : :first_air_date_year] = year if year
      first = get("/search/#{kind}", params).fetch("results", []).first
      first && details(first["id"], kind)
    end

    def details(id, kind)
      extra = kind == "movie" ? "release_dates,watch/providers,credits" : "content_ratings,watch/providers,credits"
      d = get("/#{kind}/#{id.to_i}", { append_to_response: extra })
      name = kind == "movie" ? d["title"] : d["name"]
      date = kind == "movie" ? d["release_date"] : d["first_air_date"]
      Title.new(
        tmdb_id: d["id"], kind: kind, title: name.to_s, year: year_label(d, kind, date),
        overview: d["overview"].to_s, poster_url: (IMAGES + d["poster_path"] if d["poster_path"].present?),
        rating: rating(d, kind), by: by(d, kind), where: where(d), genres: Array(d["genres"]).map { |g| g["name"] },
        url: "#{SITE}/#{kind}/#{d['id']}", adult: d["adult"] == true
      )
    end

    def rating(d, kind)
      if kind == "movie"
        us = Array(d.dig("release_dates", "results")).find { |r| r["iso_3166_1"] == "US" }
        Array(us&.dig("release_dates")).map { |r| r["certification"] }.compact_blank.first
      else
        Array(d.dig("content_ratings", "results")).find { |r| r["iso_3166_1"] == "US" }&.dig("rating").presence
      end
    end

    def by(d, kind)
      if kind == "movie"
        Array(d.dig("credits", "crew")).select { |c| c["job"] == "Director" }.map { |c| c["name"] }.first(2).join(" & ").presence
      else
        Array(d["created_by"]).map { |c| c["name"] }.first(2).join(" & ").presence
      end
    end

    def where(d)
      results = d.dig("watch/providers", "results") || {}
      REGIONS.each do |region|
        names = Array(results.dig(region, "flatrate")).map { |p| p["provider_name"] }
                     .reject { |n| n.match?(/with ads|channel|amazon channel/i) }.uniq
        # "Paramount Plus" and "Paramount Plus Premium" are one service.
        names = names.reject { |n| names.any? { |other| other != n && n.start_with?(other) } }.first(2)
        return names.join(", ") if names.any?
      end
      nil
    end

    def year_label(d, kind, date)
      start = date.to_s[0, 4].presence
      return start if kind == "movie" || start.nil?

      d["in_production"] ? "#{start}–" : [ start, d["last_air_date"].to_s[0, 4] ].uniq.join("–")
    end

    def get(path, params = {})
      raise Http::Error, "TMDB is not set up (TMDB_READ_TOKEN)" unless configured?

      query = params.dup
      query[:api_key] = api_key if token.blank?
      url = "#{API}#{path}#{"?#{query.to_query}" if query.any?}"
      headers = token.present? ? { "Authorization" => "Bearer #{token}" } : {}
      JSON.parse(Http.get(url, accept: "application/json", headers: headers))
    end
  end
end
