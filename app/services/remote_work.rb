# frozen_string_literal: true

# Remote AI work guides (/remote-work): which AI-training platforms a person
# can really get work on, with a step-by-step guide, a flyer and a ready
# write-up to share for each one. The content lives in config/remote_work.yml,
# one edition per audience: the worldwide edition at /remote-work and country
# editions at /remote-work/<key>. Every status carries the date it was
# checked against the platform's own page.
module RemoteWork
  DEFAULT_EDITION = "global"
  STATUSES = %w[open some closed].freeze

  Step = Data.define(:number, :title, :text)
  Source = Data.define(:label, :url)
  Fact = Data.define(:title, :text)
  Other = Data.define(:name, :status, :text)

  Guide = Data.define(:edition_key, :slug, :name, :status, :hook, :tagline, :best_for, :work, :pay, :paid_via,
                      :official_url, :official_label, :why, :steps, :dos, :donts, :note, :sources, :label) do
    def open? = status == "open"
    def closed? = status == "closed"
    def flyer_path = "#{RemoteWork.share_dir(edition_key)}/#{slug}-portrait.png"
    def preview_path = "#{RemoteWork.share_dir(edition_key)}/#{slug}-landscape.jpg"
  end

  Edition = Data.define(:key, :title, :name, :labels, :ask, :audience, :checked_on, :headline, :lede,
                        :guides, :others, :rules, :red_flags, :money) do
    def default? = key == DEFAULT_EDITION
    def find(slug) = guides.find { |guide| guide.slug == slug.to_s }
    def status_label(status) = labels.fetch(status)
    # A guide may carry a label of its own (the how-to-check guide is not a platform).
    def guide_label(guide) = guide.label || status_label(guide.status)
    def path = default? ? "/remote-work" : "/remote-work/#{key}"
    def guide_path(guide) = "#{path}/#{guide.slug}"
    def flyer_path = "#{RemoteWork.share_dir(key)}/overview-portrait.png"
    def preview_path = "#{RemoteWork.share_dir(key)}/overview-landscape.jpg"
    def checked_label = checked_on.strftime("%-d %B %Y")
  end

  module_function

  def edition(key = DEFAULT_EDITION) = editions[key.to_s]

  def editions
    @editions ||= YAML.safe_load_file(Rails.root.join("config/remote_work.yml"), permitted_classes: [ Date ])
                      .to_h { |key, data| [ key, build_edition(key, data) ] }.freeze
  end

  # The country editions: every edition but the worldwide one.
  def country_keys = editions.keys - [ DEFAULT_EDITION ]

  # Where an edition's flyers live under public/.
  def share_dir(key) = key == DEFAULT_EDITION ? "/share/remote-work" : "/share/remote-work/#{key}"

  # The write-up that goes out with a guide's flyer: the headline, the steps
  # in one line each, the warning and the link.
  def share_text(guide, edition, url)
    steps = guide.steps.map { |step| "#{step.number}. #{step.title}" }.join("\n")
    intro = guide.closed? ? "What to do instead:" : "How to get in, step by step:"
    <<~TEXT.strip
      #{guide.hook}

      #{guide.tagline}

      #{intro}
      #{steps}

      No real platform charges you to apply. Never pay for a slot or an account.

      The full guide is free on Brethreign (checked #{edition.checked_label}):
      #{url}
    TEXT
  end

  # The write-up for the whole board.
  def overview_share_text(edition, url)
    lines = edition.guides.map { |guide| "#{status_mark(guide.status)} #{guide.name}: #{edition.guide_label(guide)}" }
    <<~TEXT.strip
      #{edition.headline}

      We checked each platform's own rules on #{edition.checked_label}:
      #{lines.join("\n")}

      Step-by-step guides for each one, free on Brethreign. Never pay anyone for a slot or an account.
      #{url}
    TEXT
  end

  def status_mark(status) = { "open" => "✅", "some" => "🟡", "closed" => "⛔" }.fetch(status)

  def build_edition(key, data)
    Edition.new(
      key: key, title: data["title"], name: data["name"], labels: data["labels"].freeze, ask: data["ask"],
      audience: data["audience"],
      checked_on: data["checked_on"], headline: data["headline"], lede: data["lede"],
      guides: data["guides"].map { |guide| build_guide(key, guide) }.freeze,
      others: data["others"].map { |name, status, text| Other.new(name: name, status: status, text: text) }.freeze,
      rules: facts(data["rules"]), red_flags: data["red_flags"].freeze, money: facts(data["money"])
    )
  end

  def build_guide(edition_key, data)
    Guide.new(
      edition_key: edition_key, label: data["label"],
      **data.slice("slug", "name", "status", "hook", "tagline", "best_for", "work", "pay", "paid_via",
                   "official_url", "official_label", "why", "dos", "donts", "note").transform_keys(&:to_sym),
      steps: data["steps"].each_with_index.map { |step, index| Step.new(number: index + 1, title: step["title"], text: step["text"]) }.freeze,
      sources: data["sources"].map { |label, url| Source.new(label: label, url: url) }.freeze
    )
  end

  def facts(rows) = rows.map { |title, text| Fact.new(title: title, text: text) }.freeze
end
