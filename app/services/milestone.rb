# frozen_string_literal: true

# A milestone shared to the feed ("I'm starting a new position as … at …",
# "I've completed …"): the data a celebration card carries (posts.milestone),
# built on the server from what the member typed, and read back for the feed
# card, the post page and the alert followers get.
#
# Nothing in it is trusted from the browser: the kind must be one we know, and
# every string is squished and clipped.
class Milestone
  TITLE_MAX = 120
  ORG_MAX = 120
  NOTE_MAX = 1_000
  THANKS = "To God be the glory."

  # label: the picker tile. card: the heading on the card. sentence: what the
  # member is saying (%{title}, %{org}, %{years}); *_with_org is used when the
  # optional second field is filled. fields: what the form asks for.
  Kind = Struct.new(:key, :group, :emoji, :label, :card, :sentence, :sentence_with_org, :fields, keyword_init: true) do
    def field(name) = fields[name]
    def asks?(name) = fields.key?(name)
    def needs?(name) = fields.dig(name, :required) ? true : false
  end

  KINDS = [
    Kind.new(key: "new_position", group: :work, emoji: "💼", label: "New position", card: "Starting a new position",
             sentence: "I'm starting a new position as %{title}", sentence_with_org: "I'm starting a new position as %{title} at %{org}",
             fields: { title: { label: "Your new role", hint: "Product Designer", required: true },
                       org: { label: "Where", hint: "Company or organisation" } }),
    Kind.new(key: "promotion", group: :work, emoji: "📈", label: "Promotion", card: "Promoted",
             sentence: "I've been promoted to %{title}", sentence_with_org: "I've been promoted to %{title} at %{org}",
             fields: { title: { label: "Your new role", hint: "Senior Engineer", required: true },
                       org: { label: "Where", hint: "Company or organisation" } }),
    Kind.new(key: "work_anniversary", group: :work, emoji: "🎉", label: "Work anniversary", card: "Work anniversary",
             sentence: "I'm celebrating %{years} in my work", sentence_with_org: "I'm celebrating %{years} at %{org}",
             fields: { years: { label: "How many years", hint: "3", required: true },
                       org: { label: "Where", hint: "Company or organisation" } }),
    Kind.new(key: "launch", group: :work, emoji: "🚀", label: "Launched something", card: "Just launched",
             sentence: "I've launched %{title}", sentence_with_org: "I've launched %{title} with %{org}",
             fields: { title: { label: "What you launched", hint: "My bakery, a new app, a book", required: true },
                       org: { label: "With (optional)", hint: "A team or partner" } }),
    Kind.new(key: "certification", group: :learning, emoji: "🏅", label: "New certification", card: "New certification",
             sentence: "I've earned a new certification: %{title}", sentence_with_org: "I've earned a new certification: %{title} from %{org}",
             fields: { title: { label: "Certification", hint: "AWS Cloud Practitioner", required: true },
                       org: { label: "Issued by", hint: "Amazon Web Services" } }),
    Kind.new(key: "course", group: :learning, emoji: "📚", label: "Completed a course", card: "Course completed",
             sentence: "I've completed %{title}", sentence_with_org: "I've completed %{title} with %{org}",
             fields: { title: { label: "Course", hint: "Responsive Web Design", required: true },
                       org: { label: "With", hint: "freeCodeCamp" } }),
    Kind.new(key: "graduation", group: :learning, emoji: "🎓", label: "Graduation", card: "Graduated",
             sentence: "I've graduated with %{title}", sentence_with_org: "I've graduated with %{title} from %{org}",
             fields: { title: { label: "Qualification", hint: "BSc Computer Science", required: true },
                       org: { label: "School", hint: "University of Lagos" } }),
    Kind.new(key: "wedding", group: :life, emoji: "💍", label: "Wedding", card: "Just married",
             sentence: "We got married", sentence_with_org: "We got married",
             fields: {}),
    Kind.new(key: "new_baby", group: :life, emoji: "👶", label: "New baby", card: "A new baby",
             sentence: "We've welcomed a new baby", sentence_with_org: "We've welcomed a new baby",
             fields: {}),
    Kind.new(key: "baptism", group: :life, emoji: "🕊️", label: "Baptism", card: "Baptised",
             sentence: "I've been baptised", sentence_with_org: "I've been baptised at %{org}",
             fields: { org: { label: "Where (optional)", hint: "Your church" } })
  ].index_by(&:key).freeze

  GROUPS = { work: "Work", learning: "Learning", life: "Life and faith" }.freeze

  # One-tap replies under someone's milestone.
  CHEERS = [ "Congratulations! 🎉", "Well deserved 👏", "So happy for you!", "To God be the glory 🙌" ].freeze

  attr_reader :data, :kind

  def self.kind(key) = KINDS[key.to_s]

  # The hash to store on the post, or nil when it isn't a milestone we can show.
  def self.build(kind:, title: nil, org: nil, years: nil, thanks: false)
    kind = self.kind(kind) or return nil
    # Only what this occasion asks for is kept; anything else is dropped.
    title = kind.asks?(:title) ? clip(title, TITLE_MAX) : nil
    org = kind.asks?(:org) ? clip(org, ORG_MAX) : nil
    years = kind.asks?(:years) ? years.to_i.clamp(0, 80) : nil
    years = nil if years.to_i.zero?
    return nil if kind.needs?(:title) && title.blank?
    return nil if kind.needs?(:years) && years.nil?

    { "v" => 1, "kind" => kind.key, "title" => title.presence, "org" => org.presence, "years" => years,
      "thanks" => (thanks ? true : nil) }.compact
  end

  def self.clip(value, max) = value.to_s.squish.truncate(max, separator: " ", omission: "…").presence

  def self.from(post)
    data = post.milestone
    return unless data.is_a?(Hash)

    kind = self.kind(data["kind"]) or return nil
    new(kind, data)
  end

  def initialize(kind, data)
    @kind = kind
    @data = data
  end

  def title = data["title"].presence
  def org = data["org"].presence
  def years = data["years"].to_i.positive? ? data["years"].to_i : nil
  def thanks? = data["thanks"] == true
  def emoji = kind.emoji
  def card_title = kind.card
  def years_label = years && "#{years} #{'year'.pluralize(years)}"

  # "I'm starting a new position as Product Designer at Acme"
  # A Page speaks as "we": "We've launched …".
  def sentence(plural: false)
    template = org ? kind.sentence_with_org : kind.sentence
    line = format(template, title: title, org: org, years: years_label)
    plural ? line.sub(/\AI'm /, "We're ").sub(/\AI've /, "We've ") : line
  end

  # What the member is saying, whole: "I'm happy to share that … !"
  def announcement = "I'm happy to share that #{sentence.sub(/\AI/, 'I').sub(/\AWe/, 'we')}!"

  # The same in the third person, for alerts: "is starting a new position as …".
  def about
    sentence.sub(/\AI'm /, "is ").sub(/\AI've /, "has ").sub(/\AWe got /, "got ").sub(/\AWe've /, "has ")
  end
end
