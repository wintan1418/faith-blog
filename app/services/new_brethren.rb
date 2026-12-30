# frozen_string_literal: true

# "New brethren": members who joined this week, for the strip a little way
# down the feed (feed/_new_brethren), so new people get seen and followed.
# Of 287 members who joined in one 30-day stretch, 229 followed nobody and
# 222 had two followers or fewer; the desktop sidebar was the only place
# they showed.
#
# Up to LIMIT members who joined in the last WINDOW, active, with a photo,
# not under 18, newest first. Never the viewer, anyone they follow, anyone
# they said "Not interested" to, anyone blocked either way, or the house
# accounts (PeopleToFollow.excluded_ids).
#
# The candidates are the same for everyone, so their ids are cached for a few
# minutes; each viewer's list then drops their own exclusions.
class NewBrethren
  Tile = Struct.new(:user, :line, :welcome_post, :connected, keyword_init: true)

  LIMIT = 8
  WINDOW = 7.days
  CANDIDATES = 60
  CACHE_TTL = 5.minutes

  def self.for(viewer, limit: LIMIT) = new(viewer).tiles(limit: limit)

  # Closing the strip hides it for the rest of the week; next week's newcomers bring it back.
  def self.dismiss_key(today = Date.current) = "new-brethren-#{today.cwyear}w#{today.cweek}"

  def initialize(viewer)
    @viewer = viewer
  end

  def tiles(limit: LIMIT)
    return [] if @viewer.nil? || @viewer.card_dismissed?(self.class.dismiss_key)

    excluded = PeopleToFollow.excluded_ids(@viewer)
    ids = candidate_ids.reject { |id| excluded.include?(id) }
    return [] if ids.empty?

    users = User.active.where(id: ids).includes(profile: [ :city, { avatar_attachment: :blob } ]).index_by(&:id)
    people = ids.filter_map { |id| users[id] }.first(limit)
    build(people)
  rescue StandardError => e
    Rails.logger.warn("[new-brethren] #{e.class}: #{e.message}")
    []
  end

  def candidate_ids
    Rails.cache.fetch("new-brethren/v1", expires_in: CACHE_TTL) { self.class.candidate_ids }
  rescue StandardError
    self.class.candidate_ids
  end

  def self.candidate_ids
    User.active.newcomers(WINDOW).where.not(username: PeopleToFollow::HOUSE)
        .joins(profile: :avatar_attachment).merge(Profile.adults_or_unknown)
        .order(created_at: :desc).limit(CANDIDATES).pluck(:id)
  end

  private

  # "Say welcome" opens a message to a connection; for anyone else it opens
  # their newest breath to reply to (messages are for connections only).
  def build(people)
    ids = people.map(&:id)
    connected = @viewer.connection_ids.to_set
    newest = Post.published.named.personal.where(user_id: ids)
                 .reorder(Arel.sql("posts.user_id, posts.published_at DESC"))
                 .pluck(Arel.sql("DISTINCT ON (posts.user_id) posts.user_id"), :slug).to_h
    people.map do |person|
      Tile.new(user: person, line: line_for(person), welcome_post: newest[person.id],
               connected: connected.include?(person.id))
    end
  end

  def line_for(person)
    profile = person.profile
    city = profile.city&.name || profile.location.to_s.split(",").first.to_s.strip if profile&.city_shown_to_everyone?
    return city if city.present?

    days = (Date.current - person.created_at.to_date).to_i
    days.zero? ? "Joined today" : "Joined #{days} #{'day'.pluralize(days)} ago"
  end
end
