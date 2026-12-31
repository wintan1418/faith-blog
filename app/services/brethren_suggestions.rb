# frozen_string_literal: true

# "Brethren you may know" (LinkedIn's "People you may know").
#
# Scores everyone the viewer isn't already connected to by what they share,
# strongest first, and keeps the best reason to show on the card:
#   same assembly · mutual brethren · same organisation · same profession ·
#   shared skills · same city · nearby (Breathers around you) · same rooms
# with a small lift for someone new with few followers (add_newcomers).
# Only public information is used (the private Brethren Card is never read).
class BrethrenSuggestions
  # reasons: up to three [text, kind], strongest first (reason/kind: the first).
  Suggestion = Struct.new(:user, :score, :reason, :kind, :mutuals, :reasons, keyword_init: true)

  # The tabs on "People you may know": which reasons each one keeps.
  TABS = {
    "near" => %i[city nearby country],
    "field" => %i[organization profession skill],
    "church" => %i[assembly]
  }.freeze

  WEIGHTS = { assembly: 40, organization: 25, profession: 15, mutual: 10, city: 8, newcomer: 6, nearby: 5, room: 3, skill: 4, country: 2 }.freeze
  CAPS = { mutual: 50, room: 12, skill: 12 }.freeze
  # Each source (same assembly, city, skills, work, rooms, mutuals) reads at
  # most this many candidates, newest members first, so a big church or city
  # can't make a feed load pull thousands of rows.
  SOURCE_CAP = 500
  # Scored candidates are cached per member; follows, connection changes and
  # profile edits clear it (BrethrenSuggestions.expire). Dismissals, requests
  # and blocks are re-checked on every read, so they apply at once.
  CACHE_TTL = 3.hours
  CACHED_CANDIDATES = 100
  # A small lift for someone new and quiet (joined in the last NEWCOMER_WINDOW,
  # fewer than User::QUIET_FOLLOWERS followers), only among people who already
  # share something with the viewer: it never brings in strangers.
  NEWCOMER_WINDOW = 21.days
  # Locations that say nothing about where someone is.
  VAGUE_CITIES = %w[online remote worldwide everywhere global earth].freeze

  def self.for(user, limit: 10, tab: nil) = new(user).call(limit, kinds: TABS[tab.to_s])

  def self.cache_key(user_id) = "brethren_suggestions/v3/#{user_id}"

  def self.expire(*user_ids)
    user_ids.flatten.compact.uniq.each { |id| Rails.cache.delete(cache_key(id)) }
  end

  def initialize(user)
    @user = user
    @scores = Hash.new(0)
    @reasons = Hash.new { |h, k| h[k] = [] } # [weight, text, kind]
    @mutual_ids = {} # suggested id => ids of my connections they know
  end

  def call(limit, kinds: nil)
    return [] unless @user

    ranked = Rails.cache.fetch(self.class.cache_key(@user.id), expires_in: CACHE_TTL) { rank }
    excluded = excluded_ids.to_set
    ranked = ranked.reject { |c| excluded.include?(c[:id]) }
    ranked = ranked.select { |c| Array(c[:reasons]).any? { |(_text, kind)| kinds.include?(kind.to_sym) } } if kinds
    picks = still_placed(ranked.first(limit * 2)).first(limit)
    ids = picks.map { |c| c[:id] }

    users = User.active.where(id: ids).includes(:experiences, profile: { avatar_attachment: :blob }).index_by(&:id)
    faces = User.where(id: picks.flat_map { |c| c[:mutual_ids] }.uniq)
                .includes(profile: { avatar_attachment: :blob }).index_by(&:id)
    picks.filter_map do |c|
      next unless users[c[:id]]

      mutuals = c[:mutual_ids].filter_map { |mid| faces[mid] }
      Suggestion.new(user: users[c[:id]], score: c[:score], reason: c[:reason], kind: c[:kind], mutuals: mutuals,
                     reasons: Array(c[:reasons]).map { |(text, kind)| [ text, kind.to_sym ] })
    end
  end

  private

  # The best CACHED_CANDIDATES as plain hashes (cache-friendly), strongest first.
  def rank
    add_assembly
    add_mutuals
    add_work
    add_skills
    add_city
    add_country
    add_nearby
    add_rooms
    add_newcomers

    ids = (@scores.keys - excluded_ids).sort_by { |id| -@scores[id] }.first(CACHED_CANDIDATES)
    ids.map do |id|
      # What they share leads; "New to Brethreign" only adds to it.
      top = @reasons[id].sort_by { |points, _text, kind| [ kind == :newcomer ? 1 : 0, -points ] }
                        .uniq { |_p, _t, kind| kind }.first(3)
      _points, reason, kind = top.first
      { id: id, score: @scores[id], reason: reason, kind: kind, mutual_ids: @mutual_ids[id].to_a.first(3),
        reasons: top.map { |_p, text, k| [ text, k ] } }
    end
  end

  def profile = @user.profile

  # Candidate profiles/rows minus people already excluded, newest first, capped.
  def capped(scope, user_column = :user_id)
    scope.where.not(user_column => excluded_ids).order(user_column => :desc).limit(SOURCE_CAP)
  end

  def bump(ids_with_counts, kind, &reason)
    ids_with_counts.each do |id, count|
      next if id == @user.id

      points = WEIGHTS[kind] * count
      points = [ points, CAPS[kind] ].min if CAPS[kind]
      @scores[id] += points
      @reasons[id] << [ points, reason.call(count), kind ]
    end
  end

  def add_assembly
    return if profile&.assembly_key.blank?

    ids = capped(Profile.where(assembly_key: profile.assembly_key)).pluck(:user_id)
    bump(ids.index_with(1), :assembly) { "Also at #{profile.assembly}" }
  end

  def add_mutuals
    mine = my_connection_ids
    return if mine.empty?

    accepted = ConnectionRequest.accepted
    # [their id, my connection who knows them]
    pairs = capped(accepted.where(sender_id: mine), :receiver_id).limit(SOURCE_CAP * 4).pluck(:receiver_id, :sender_id) +
            capped(accepted.where(receiver_id: mine), :sender_id).limit(SOURCE_CAP * 4).pluck(:sender_id, :receiver_id)
    @mutual_ids = pairs.group_by(&:first).transform_values { |list| list.map(&:last).uniq }
    bump(@mutual_ids.transform_values(&:size), :mutual) { |n| "#{n} mutual #{n == 1 ? 'brother or sister' : 'brethren'}" }
  end

  def add_work
    roles = @user.experiences.to_a
    org_keys = roles.filter_map(&:organization_key).uniq
    title_keys = roles.filter_map(&:title_key).uniq

    if org_keys.any?
      by_org = capped(Experience.where(organization_key: org_keys)).pluck(:user_id, :organization).uniq(&:first)
      by_org.each { |id, org| bump({ id => 1 }, :organization) { "Also at #{org}" } }
    end
    return if title_keys.empty?

    capped(Experience.where(title_key: title_keys)).pluck(:user_id, :title).uniq(&:first).each do |id, title|
      bump({ id => 1 }, :profession) { "Fellow #{title.downcase}" }
    end
  end

  def add_skills
    skills = profile&.skills.to_a.map(&:downcase)
    return if skills.empty?

    capped(Profile.where("skills && ARRAY[?]::varchar[]", profile.skills)).pluck(:user_id, :skills).each do |id, theirs|
      shared = theirs.map(&:downcase) & skills
      bump({ id => shared.size }, :skill) { "Also into #{theirs.find { |s| s.downcase == shared.first }}" } if shared.any?
    end
  end

  # Same city, by the picked city or the typed one, among members who show
  # their city to everyone (a city kept for connections or private isn't used).
  def add_city
    key = profile&.city_key
    return if (key.blank? || VAGUE_CITIES.include?(key)) && profile&.city_id.blank?

    same = Profile.where(city_key: key.presence || "-")
    same = same.or(Profile.where(city_id: profile.city_id)) if profile.city_id
    city = profile.city&.name || profile.location.to_s.split(",").first.to_s.strip
    ids = capped(same.where(city_visibility: :everyone).adults_or_unknown).pluck(:user_id)
    bump(ids.index_with(1), :city) { "Also in #{city}" }
  end

  # Fellow countrymen: members from the same country who show it to everyone.
  # A light reason, so a shared city, work or church still comes first.
  def add_country
    code = profile&.country_code
    return if code.blank?

    ids = capped(Profile.listed_in_country(code)).pluck(:user_id)
    bump(ids.index_with(1), :country) { "Also from #{CountryNames.in_sentence(code)}" }
  end

  # Brethren within 50 km (another city) who turned on Breathers around you.
  def add_nearby
    return unless profile&.city && !profile.minor?

    city = profile.city
    near = Profile.joins(:city).where(show_in_nearby: true, city_visibility: :everyone).adults_or_unknown
                  .where.not(city_id: city.id)
                  .where("#{City::DISTANCE_SQL} <= :km", lat: city.lat, lng: city.lng, km: BreathersAround::NEAR_KM)
    capped(near).pluck(:user_id, "cities.name").each do |id, name|
      bump({ id => 1 }, :nearby) { "Near you, in #{name}" }
    end
  end

  # Cached reasons about where someone lives are re-checked on every read, so a
  # member who hides their city or turns Breathers around you off drops out at
  # once: their place reasons go, and so do they if nothing else is left.
  PLACE_KINDS = %i[city nearby country].freeze

  def still_placed(picks)
    placed = picks.select { |c| place_kinds(c).any? }.map { |c| c[:id] }
    return picks if placed.empty?

    ok = Profile.where(user_id: placed, city_visibility: :everyone)
    nearby_ok = ok.where(show_in_nearby: true).pluck(:user_id).to_set
    ok = ok.pluck(:user_id).to_set
    picks.filter_map do |c|
      allowed = ->(kind) { kind.to_sym == :nearby ? nearby_ok.include?(c[:id]) : ok.include?(c[:id]) }
      reasons = Array(c[:reasons]).select { |(_t, kind)| !PLACE_KINDS.include?(kind.to_sym) || allowed.call(kind) }
      next if PLACE_KINDS.include?(c[:kind].to_sym) && !allowed.call(c[:kind])

      c.merge(reasons: reasons)
    end
  end

  def place_kinds(candidate)
    ([ candidate[:kind] ] + Array(candidate[:reasons]).map(&:last)).map(&:to_sym) & PLACE_KINDS
  end

  def add_rooms
    room_ids = RoomMembership.where(user_id: @user.id).pluck(:room_id)
    return if room_ids.empty?

    shared = capped(RoomMembership.where(room_id: room_ids)).limit(SOURCE_CAP * 4).pluck(:user_id, :room_id)
                           .group_by(&:first).transform_values { |pairs| pairs.map(&:last) }
    names = Room.where(id: room_ids).pluck(:id, :name).to_h
    shared.each do |id, rooms|
      bump({ id => rooms.size }, :room) { |n| n == 1 ? "Both in #{names[rooms.first]}" : "In #{n} of the same rooms" }
    end
  end

  # Runs last: only people who already scored can get it.
  def add_newcomers
    return if @scores.empty?

    ids = User.newcomers(NEWCOMER_WINDOW).quiet.where(id: @scores.keys - excluded_ids).pluck(:id)
    bump(ids.index_with(1), :newcomer) { "New to Brethreign" }
  end

  def my_connection_ids =@my_connection_ids ||= @user.connection_ids

  # Already connected, asked, dismissed, blocked, or yourself.
  def excluded_ids
    @excluded_ids ||= begin
      pending = ConnectionRequest.pending
      ([ @user.id ] + my_connection_ids +
        pending.where(sender_id: @user.id).pluck(:receiver_id) + pending.where(receiver_id: @user.id).pluck(:sender_id) +
        @user.suggestion_dismissals.pluck(:dismissed_user_id) +
        MessageBlock.where(blocker_id: @user.id).pluck(:blocked_id) +
        MessageBlock.where(blocked_id: @user.id).pluck(:blocker_id)).uniq
    end
  end
end
