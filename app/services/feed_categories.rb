# frozen_string_literal: true

# "Make your feed yours": the categories a member can filter the main feed by,
# and what belongs to each. Nothing is stored per post: a post's categories
# come from who posted it and where.
#
# - A member's own post is People, and also takes its room's category
#   (a breath in The Married Room is People and Love & Family).
# - A Page's post takes the Page's category: each writing bot's Page maps to
#   its topic (Style Notes is Style), churches and ministries are Faith.
# - An Updates piece (BotItem) takes its bot's category.
module FeedCategories
  Category = Data.define(:key, :name, :short, :blurb, :icon, :color)

  ALL = [
    Category.new(key: "people",    name: "People",         short: "People",   blurb: "Posts from members",          icon: "users",     color: "#0d6a4b"),
    Category.new(key: "faith",     name: "Faith",          short: "Faith",    blurb: "Prayer, Bible, testimonies",  icon: "church",    color: "#8a6a22"),
    Category.new(key: "news",      name: "News & World",   short: "News",     blurb: "Briefing, world events",      icon: "newspaper", color: "#1d4ed8"),
    Category.new(key: "sports",    name: "Sports",         short: "Sports",   blurb: "Results and big moments",     icon: "trophy",    color: "#c2410c"),
    Category.new(key: "style",     name: "Style",          short: "Style",    blurb: "Gowns, kaftans, shoes",       icon: "shirt",     color: "#7a2e4a"),
    Category.new(key: "travel",    name: "Travel",         short: "Travel",   blurb: "Places worth seeing",         icon: "globe",     color: "#0e7490"),
    Category.new(key: "film",      name: "Film",           short: "Film",     blurb: "Documentaries and picks",     icon: "film",      color: "#6d28d9"),
    Category.new(key: "facts",     name: "Fun facts",      short: "Fun facts", blurb: "Did You Know?, a word a day", icon: "lightbulb", color: "#a16207"),
    Category.new(key: "careers",   name: "Careers & Tech", short: "Careers",  blurb: "Paths, jobs, skills",         icon: "briefcase", color: "#334155"),
    Category.new(key: "family",    name: "Love & Family",  short: "Family",   blurb: "Marriage, parenting, singles", icon: "heart",    color: "#be123c"),
    Category.new(key: "wellbeing", name: "Wellbeing",      short: "Wellbeing", blurb: "Health, fitness, food, mind", icon: "leaf",      color: "#15803d")
  ].freeze
  BY_KEY = ALL.index_by(&:key).freeze
  KEYS = BY_KEY.keys.freeze

  # The writing bots' Pages (BotPages), by handle.
  PAGE_HANDLES = {
    "briefing" => "news", "aroundtheworld" => "news", "sportsroundup" => "sports",
    "stylenotes" => "style", "wanderlist" => "travel", "docuclub" => "film",
    "didyouknow" => "facts", "wordsmith" => "facts",
    "careercompass" => "careers", "techbro" => "careers", "bookclub" => "faith"
  }.freeze
  # Members' own Pages of these kinds count as Faith; other Pages have no
  # category and show only in the unfiltered feed.
  FAITH_PAGE_KINDS = %w[church ministry fellowship].freeze

  # Rooms: by slug first, then by the room's type.
  ROOM_SLUGS = {
    "single-brothers" => "family", "single-ladies" => "family", "the-married-room" => "family", "parents-room" => "family",
    "fitness-wellness" => "wellbeing", "recipe-room" => "wellbeing",
    "brethren-in-tech" => "careers", "brethren-in-business" => "careers",
    "music-worship" => "faith", "missions-outreach" => "faith"
  }.freeze
  ROOM_TYPES = {
    "prayers" => "faith", "scripture" => "faith", "testimonies" => "faith", "growth" => "faith",
    "questions" => "faith", "struggles" => "wellbeing"
  }.freeze

  # Updates bots (Bots::Catalog keys).
  BOTS = {
    "news" => "news", "sports" => "sports", "jobs" => "careers", "work" => "careers", "courses" => "careers",
    "tech" => "careers", "screen" => "film", "music" => "faith", "health" => "wellbeing", "food" => "wellbeing",
    "fitness" => "wellbeing"
  }.freeze

  # Under the News chip: label => BotItem topic (nil is everything).
  NEWS_TOPICS = { "top" => nil, "world" => "world", "africa" => "nigeria", "business" => "business",
                  "tech" => "tech", "politics" => "politics" }.freeze
  NEWS_TOPIC_LABELS = { "top" => "Top", "world" => "World", "africa" => "Africa", "business" => "Business",
                        "tech" => "Tech", "politics" => "Politics" }.freeze

  module_function

  def find(key) = BY_KEY[key.to_s]

  # Known keys only, in display order, no repeats. Every category picked is the
  # same as none picked: everything.
  def normalize(keys)
    picked = KEYS & Array(keys).map(&:to_s)
    picked.size == KEYS.size ? [] : picked
  end

  # Posts in any of `keys` (an OR). Call with normalized, non-empty keys.
  def posts_scope(keys)
    parts = []
    parts << Post.where(page_id: nil) if keys.include?("people")
    page_ids = page_ids_for(keys)
    parts << Post.where(page_id: page_ids) if page_ids.any?
    room_ids = room_ids_for(keys)
    parts << Post.where(room_id: room_ids) if room_ids.any?
    parts.reduce(:or) || Post.none
  end

  def page_ids_for(keys)
    handles = PAGE_HANDLES.select { |_, category| keys.include?(category) }.keys
    ids = handles.any? ? Page.where("lower(pages.handle) IN (?)", handles).pluck(:id) : []
    ids |= Page.where(category: FAITH_PAGE_KINDS).where.not("lower(pages.handle) IN (?)", PAGE_HANDLES.keys).pluck(:id) if keys.include?("faith")
    ids
  end

  def room_ids_for(keys)
    slugs = ROOM_SLUGS.select { |_, category| keys.include?(category) }.keys
    types = ROOM_TYPES.select { |_, category| keys.include?(category) }.keys
    scope = Room.where(slug: slugs)
    scope = scope.or(Room.where(room_type: types).where.not(slug: ROOM_SLUGS.keys)) if types.any?
    slugs.any? || types.any? ? scope.pluck(:id) : []
  end

  def bots_for(keys) = BOTS.select { |_, category| keys.include?(category) }.keys

  def for_room(room)
    return nil unless room

    ROOM_SLUGS[room.slug] || ROOM_TYPES[room.room_type.to_s]
  end

  def for_page(page)
    PAGE_HANDLES[page.handle.to_s.downcase] || ("faith" if FAITH_PAGE_KINDS.include?(page.category.to_s))
  end

  # The one category a card is labelled with (nil for a Page with none).
  def for_post(post)
    key = post.page_id ? (post.page && for_page(post.page)) : (for_room(post.room) || "people")
    BY_KEY[key]
  end

  def for_bot_item(item) = BY_KEY[BOTS[item.bot.to_s]]
end
