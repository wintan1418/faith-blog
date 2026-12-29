# frozen_string_literal: true

module Fellowship
  # The passage sets in config/fellowship.yml: themes of three passages,
  # each with its KJV text verse by verse, one question, the key verse the
  # Reveal shows and a one-line takeaway for the end card.
  module Passages
    ROUNDS = 3
    SURPRISE = "surprise"

    Verse = Data.define(:n, :text)
    Passage = Data.define(:id, :theme, :reference, :book, :osis, :chapter, :verses, :key_verse,
                          :question, :takeaway) do
      def first_verse = verses.first.n
      def last_verse = verses.last.n
      def key_text = verses.find { |v| v.n == key_verse }&.text.to_s
      def key_reference = "#{reference.split(':').first}:#{key_verse}"
      # "John 15", for the theme chip.
      def chapter_label = reference.split(":").first
    end
    Theme = Data.define(:key, :name, :passages)

    def self.load(path = Rails.root.join("config/fellowship.yml"))
      YAML.load_file(path).fetch("themes").map do |row|
        passages = row.fetch("passages").map do |p|
          Passage.new(id: p.fetch("id"), theme: row.fetch("key"), reference: p.fetch("reference"),
                      book: p.fetch("book"), osis: p.fetch("osis"), chapter: p.fetch("chapter"),
                      verses: p.fetch("verses").map { |v| Verse.new(n: v.fetch("n"), text: v.fetch("text")) }.freeze,
                      key_verse: p.fetch("key_verse"), question: p.fetch("question"), takeaway: p.fetch("takeaway"))
        end
        Theme.new(key: row.fetch("key"), name: row.fetch("name"), passages: passages.freeze)
      end.freeze
    end

    THEMES = load
    BY_KEY = THEMES.index_by(&:key).freeze
    BY_ID = THEMES.flat_map(&:passages).index_by(&:id).freeze

    module_function

    def themes = THEMES
    def theme(key) = BY_KEY[key.to_s]
    def find(id) = BY_ID[id.to_s]
    def all = BY_ID.values
    def valid_theme?(key) = key.to_s == SURPRISE || BY_KEY.key?(key.to_s)

    def theme_name(key)
      key.to_s == SURPRISE ? "Surprise us" : theme(key)&.name
    end

    # Three themes for today's start screen, the same for everyone all day.
    def today(date = Date.current, count: 3)
      start = date.yday % THEMES.size
      Array.new(count) { |i| THEMES[(start + i) % THEMES.size] }
    end

    # The round's passage ids: a theme's own three, or for "Surprise us"
    # three passages from different themes, avoiding `skip` where it can.
    def pick(key, skip: [], random: Random.new)
      if (set = theme(key))
        return set.passages.first(ROUNDS).map(&:id)
      end

      fresh = THEMES.shuffle(random: random).filter_map do |t|
        options = t.passages.reject { |p| skip.include?(p.id) }
        options.sample(random: random)&.id
      end
      ids = fresh.first(ROUNDS)
      ids += all.map(&:id).shuffle(random: random).reject { |id| ids.include?(id) } if ids.size < ROUNDS
      ids.first(ROUNDS)
    end
  end
end
