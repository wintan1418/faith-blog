# frozen_string_literal: true

class Profile < ApplicationRecord
  include AttachmentValidatable

  AVATAR_MAX_BYTES = 10.megabytes

  # Associations
  belongs_to :user
  belongs_to :city, optional: true
  has_one_attached :avatar

  # Validations
  validates :bio, length: { maximum: 500 }
  validates :location, length: { maximum: 100 }
  validates :country_code, inclusion: { in: ->(_) { CountryNames.all.keys } }, allow_nil: true
  validates :faith_background, length: { maximum: 200 }
  validates :website, length: { maximum: 255 }
  validate  :avatar_content_type_and_size

  def avatar_content_type_and_size
    validate_image_attachment(:avatar, max_bytes: AVATAR_MAX_BYTES)
  end

  # The frame around a member's photo, picked in profile settings and drawn
  # everywhere their face shows (AvatarShapeHelper). Empty means a circle.
  AVATAR_SHAPES = {
    "circle" => "Circle",
    "soft" => "Soft square",
    "arch" => "Arch",
    "leaf" => "Leaf",
    "pebble" => "Pebble"
  }.freeze
  validates :avatar_shape, inclusion: { in: AVATAR_SHAPES.keys }, allow_blank: true

  def avatar_shape_key
    AVATAR_SHAPES.key?(avatar_shape) ? avatar_shape : "circle"
  end

  # Professional headline and skills (LinkedIn-style). Skills come in as a comma list.
  MAX_SKILLS = 30
  validates :headline, length: { maximum: 120 }
  validate :skills_are_short

  def skills_list=(value)
    self.skills = value.to_s.split(",").map { |s| s.squish.first(40) }.compact_blank.uniq { |s| s.downcase }.first(MAX_SKILLS)
  end

  def skills_list = skills.join(", ")

  # Industries, close to LinkedIn's top-level list so imports map cleanly.
  INDUSTRIES = [
    "Accounting", "Administration", "Agriculture", "Architecture & Planning", "Arts & Design", "Aviation",
    "Banking", "Civil Engineering", "Construction", "Consulting", "Customer Service", "Education",
    "Energy, Oil & Gas", "Engineering", "Entertainment & Media", "Environmental Services", "Events",
    "Fashion & Beauty", "Financial Services", "Food & Beverage", "Government & Public Service",
    "Healthcare & Medicine", "Hospitality & Tourism", "Human Resources", "Information Technology",
    "Insurance", "Journalism & Publishing", "Law & Legal Services", "Logistics & Supply Chain",
    "Manufacturing", "Marketing & Advertising", "Military & Security", "Mining", "Ministry & Religious Institutions",
    "Music", "Non-profit & NGOs", "Pharmaceuticals", "Photography & Film", "Real Estate", "Research & Science",
    "Retail & E-commerce", "Sales", "Social Work & Counselling", "Software Development", "Sports & Fitness",
    "Student", "Telecommunications", "Transportation", "Writing & Editing", "Other"
  ].freeze
  validates :industry, length: { maximum: 80 }

  # Prefer the list's spelling when an import or a person's typing is close.
  def industry=(value)
    text = value.to_s.squish
    super(INDUSTRIES.find { |i| i.casecmp?(text) } || text.presence)
  end

  # "Open to": what the member is looking for. The first one they hold, in this
  # order, colours the ring on their photo.
  OPEN_TO = {
    "hiring"       => { label: "Hiring",            badge: "Hiring",        colour: "gold" },
    "work"         => { label: "New work",          badge: "Open to work",  colour: "blue" },
    "mentoring"    => { label: "Mentoring others",  badge: "Mentor",        colour: "green" },
    "freelance"    => { label: "Freelance work",    badge: "Freelance",     colour: "coral" },
    "volunteering" => { label: "Volunteering",      badge: "Volunteer",     colour: "violet" }
  }.freeze
  enum :open_to_visibility, { everyone: 0, connections: 1 }, prefix: :open_to_shown_to

  def open_to=(values)
    picked = Array(values).map(&:to_s)
    super(OPEN_TO.keys & picked)
  end

  # The digital business card's colour.
  # The Brethren Card (/in/username): a film palette and one of four layouts.
  CARD_STYLES = CardPalette::IDS
  CARD_LAYOUTS = {
    "film" => "Film still",
    "badge" => "Glass badge",
    "pass" => "Wallet pass",
    "cover" => "The cover"
  }.freeze
  validates :card_style, inclusion: { in: CARD_STYLES }
  validates :card_layout, inclusion: { in: CARD_LAYOUTS.keys }

  def card_palette = CardPalette.find(card_style)

  def skills_are_short
    errors.add(:skills, "can have at most #{MAX_SKILLS}") if skills.size > MAX_SKILLS
  end

  # Birthdays: day and month are celebrated with brethren; the year is optional and never shown.
  # Dates are judged in West Africa time, where most of the community is.
  BIRTHDAY_ZONE = "Africa/Lagos"

  validates :birth_month, inclusion: { in: 1..12 }, allow_nil: true
  validates :birth_year, numericality: { only_integer: true, greater_than: 1900 }, allow_nil: true
  validate :birthday_is_a_real_date

  # Profiles whose birthday is `date` (Feb 29 birthdays are celebrated on Feb 28 in other years).
  scope :birthday_on, lambda { |date|
    scope = where(birth_month: date.month, birth_day: date.day)
    scope = scope.or(where(birth_month: 2, birth_day: 29)) if date.month == 2 && date.day == 28 && !date.leap?
    scope
  }

  def self.today_for_birthdays = Time.current.in_time_zone(BIRTHDAY_ZONE).to_date

  def birthday? = birth_month.present? && birth_day.present?

  def birthday_today?
    birthday? && Profile.where(id: id).birthday_on(Profile.today_for_birthdays).exists?
  end

  # "May 14"
  def birthday_label
    Date.new(2000, birth_month, birth_day).strftime("%B %-d") if birthday?
  end

  def birthday_is_a_real_date
    return if birth_month.blank? && birth_day.blank?
    return errors.add(:birth_day, "needs a month too") if birth_month.blank? || birth_day.blank?

    errors.add(:birth_day, "isn't a real date") unless Date.valid_date?(2000, birth_month.to_i, birth_day.to_i)
    errors.add(:birth_year, "can't be in the future") if birth_year.present? && birth_year > Date.current.year
  end

  # "Breathers around you": a member's city (never their coordinates), whether
  # they appear there (off until they choose it) and who may see the city.
  enum :city_visibility, { everyone: 0, connections: 1, only_me: 2 }, prefix: :city_shown_to
  ADULT_AGE = 18
  validate :old_enough_to_show_nearby, if: -> { show_in_nearby? && will_save_change_to_show_in_nearby? }
  before_save :sync_city_and_location
  before_save :hold_back_nearby_without_city
  # Runs after sync_city_and_location, which can change the city from typed text.
  before_save :limit_city_changes, if: :will_save_change_to_city_id?
  after_save :record_city_change, if: :saved_change_to_city_id?
  # Set by tidy-up jobs (the city backfill) that aren't the member moving.
  attr_accessor :skip_city_change_limit

  # Could be under 18. Judged on the latest possible birthday in their birth year,
  # so someone born in 2008 without a day counts as 17 until the end of 2026.
  def minor?(today = Date.current)
    return false if birth_year.blank?

    birthday = birth_month && birth_day ? Date.new(birth_year, birth_month, birth_day) : Date.new(birth_year, 12, 31)
    birthday.advance(years: ADULT_AGE) > today
  end

  # Every country with at least one member listed under it on People
  # (the same rule as listed_in_country). Codes only, never how many.
  def self.listed_country_codes
    listed = Arel.sql("COALESCE(profiles.country_code, profiles.signin_country)")
    where.not(country_code: nil).or(where.not(signin_country: nil))
         .city_shown_to_everyone.adults_or_unknown
         .where(user_id: User.active.select(:id)).distinct.pluck(listed).compact.sort
  end

  # SQL twin of minor? (profiles.birth_year etc.), for leaving under-18s out of lists.
  def self.adults_or_unknown
    where("profiles.birth_year IS NULL OR (CASE WHEN profiles.birth_month IS NULL OR profiles.birth_day IS NULL " \
          "THEN make_date(profiles.birth_year, 12, 31) " \
          "ELSE make_date(profiles.birth_year, profiles.birth_month, profiles.birth_day) END " \
          "+ INTERVAL '#{ADULT_AGE} years') <= CURRENT_DATE")
  end

  # May this viewer see where the member lives? (They always see their own.)
  def city_visible_to?(viewer)
    return false if location.blank?
    return true if viewer && viewer.id == user_id
    return true if city_shown_to_everyone?
    return false unless city_shown_to_connections? && viewer

    viewer.connected_with?(user)
  end

  def nearby_ready? = show_in_nearby? && city_id.present?

  def old_enough_to_show_nearby
    errors.add(:show_in_nearby, "is for members 18 and over") if minor?
  end

  # "Show me" without a city would leave the member invisible without saying why.
  # It used to refuse the whole save, which also lost the photo, bio and birthday
  # sent with it. Now the rest saves, the switch stays off and nearby_held_back?
  # tells the page to say why. Runs after sync_city_and_location, so a typed
  # location that names a city still counts.
  NEARBY_NEEDS_CITY = "To show you to breathers near you, pick your city from the list, then turn this on again."

  def hold_back_nearby_without_city
    @nearby_held_back = show_in_nearby? && will_save_change_to_show_in_nearby? && city_id.blank?
    self.show_in_nearby = false if @nearby_held_back
  end

  def nearby_held_back? = @nearby_held_back == true

  # May this viewer see the member's country? Same rule as the city: the
  # member's "Who can see my city and country" setting. Only a country the
  # member set (their city, a country they typed, or one they confirmed).
  def country_visible_to?(viewer)
    return false if country_code.blank?
    return true if viewer && viewer.id == user_id
    return true if city_shown_to_everyone?
    return false unless city_shown_to_connections? && viewer

    viewer.connected_with?(user)
  end

  def country_name = CountryNames.name(country_code)

  # Members anyone can find in a country list: shown to everyone, 18 or over.
  # Members who haven't set a country are listed under the one they sign in
  # from; their flag still shows only once they set or confirm it.
  def self.listed_in_country(code)
    code = code.to_s.upcase
    where(country_code: code).or(where(country_code: nil, signin_country: code))
                             .city_shown_to_everyone.adults_or_unknown
  end

  # The feed card asks "Are you in ...?" until they answer or say not now.
  def ask_country?(now = Time.current)
    country_code.blank? && (country_prompt_hidden_until.nil? || country_prompt_hidden_until <= now)
  end

  # The feed card "Add your city": members 18 and over with no city, unless
  # they said "Not now" lately. A city gives their local time and the place on
  # their Brethren Card.
  def ask_city?(now = Time.current)
    city_id.nil? && !minor? && (city_prompt_hidden_until.nil? || city_prompt_hidden_until <= now)
  end

  # The city and the location text stay in step: picking a city writes
  # "Akure, Ondo, Nigeria"; typing a location looks for the city it names.
  def sync_city_and_location
    if will_save_change_to_city_id? && city
      self.location = city.label
    elsif will_save_change_to_location?
      found = City.best_match(location)
      self.city = found
      self.location = found.label if found
    end
    sync_country
  end

  # The country follows the city, or a country typed on its own ("Australia").
  def sync_country
    if city
      self.country_code = city.country_code
    elsif will_save_change_to_location? && location.present?
      last = location.split(",").last
      typed = CountryNames.code_for(last) || City.country_code_for(City.normalize(last))
      self.country_code = typed if typed
    end
    self.country_code = country_code.to_s.upcase.presence
  end

  # A member may change their city CityChange::CHANGES_ALLOWED times in
  # CityChange::WINDOW, so nobody can hop between towns to see who lives there.
  # A first city and clearing it don't count; clearing then picking another does.
  def counted_city_change?(from_id, to_id)
    return false if to_id.blank?

    from_id.present? || CityChange.where(user_id: user_id).where.not(to_city_id: nil).exists?
  end

  # When the member may change city again (nil: now).
  def next_city_change_at = CityChange.next_change_at(user_id)

  def limit_city_changes
    @city_change_counted = persisted? && counted_city_change?(city_id_in_database, city_id)
    return if !@city_change_counted || skip_city_change_limit

    next_at = next_city_change_at
    return unless next_at

    errors.add(:base, "You've changed your city #{CityChange::CHANGES_ALLOWED} times in the last #{CityChange::WINDOW.in_days.to_i} days. " \
                      "You can change it again on #{next_at.to_date.to_fs(:long)}.")
    throw :abort
  end

  def record_city_change
    from_id, to_id = saved_change_to_city_id
    CityChange.create!(user_id: user_id, from_city_id: from_id, to_city_id: to_id,
                       counted: @city_change_counted && !skip_city_change_limit)
  end

  # Public church / assembly (the Brethren Card one stays private), plus match keys.
  validates :assembly, length: { maximum: 120 }
  before_save do
    self.assembly = assembly.to_s.squish.presence
    self.assembly_key = MatchKey.for(assembly)
    self.city_key = MatchKey.city(location)
  end

  # Assemblies people already use, most common first (for pick-from-list as you type).
  def self.popular_assemblies(limit = 300)
    where.not(assembly_key: nil).group(:assembly_key).order(Arel.sql("COUNT(*) DESC"))
         .limit(limit).pluck(Arel.sql("MIN(assembly)"))
  end

  # New profile photos get an AI look (see AvatarModerationJob).
  before_save { @avatar_changed = attachment_changes.key?("avatar") }
  after_commit :moderate_avatar, if: -> { @avatar_changed && avatar.attached? }
  # The headline (professional profile) and photo are getting-started steps.
  before_save { @onboarding_changed = will_save_change_to_headline? || attachment_changes.key?("avatar") }
  after_commit -> { OnboardingChecklist.broadcast_refresh(user) }, if: -> { @onboarding_changed }
  # A new church, city or skills changes who "brethren you may know" finds.
  after_commit -> { BrethrenSuggestions.expire(user_id) },
               if: -> { (previous_changes.keys & %w[assembly_key city_key city_id show_in_nearby city_visibility skills]).any? }

  def moderate_avatar
    @avatar_changed = false
    Ai::Moderation::Client.stub? ? AvatarModerationJob.perform_now(self) : AvatarModerationJob.perform_later(self)
  end

  # Avatar variant helpers
  def avatar_thumbnail
    avatar.variant(resize_to_fill: [ 100, 100 ])
  end

  def avatar_medium
    avatar.variant(resize_to_fill: [ 200, 200 ])
  end

  def avatar_large
    avatar.variant(resize_to_fill: [ 400, 400 ])
  end
end
