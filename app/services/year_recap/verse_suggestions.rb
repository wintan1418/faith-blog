# frozen_string_literal: true

class YearRecap
  # Verses to choose from for "your verse of the year": the ones a member
  # quoted most in their breaths this year, topped up from a short list.
  # Text is the King James Version (public domain).
  class VerseSuggestions
    Verse = Data.define(:reference, :text)

    # KJV text kept here too, so the slide works before the Bible is imported.
    FALLBACK = {
      "Psalm 133:1" => "Behold, how good and how pleasant it is for brethren to dwell together in unity!",
      "Isaiah 43:19" => "Behold, I will do a new thing; now it shall spring forth; shall ye not know it? " \
                        "I will even make a way in the wilderness, and rivers in the desert.",
      "Lamentations 3:22-23" => "It is of the LORD's mercies that we are not consumed, because his compassions fail not. " \
                                "They are new every morning: great is thy faithfulness.",
      "Jeremiah 29:11" => "For I know the thoughts that I think toward you, saith the LORD, thoughts of peace, " \
                          "and not of evil, to give you an expected end."
    }.freeze

    def initialize(user, range)
      @user = user
      @range = range
    end

    def top(limit)
      refs = (cited + FALLBACK.keys.filter_map { |text| Scripture::Reference.parse(text) }).uniq(&:plain)
      refs.lazy.filter_map { |ref| verse_for(ref) }.first(limit)
    end

    private

    def cited
      ScriptureCitation.joins(:post)
                       .where(posts: { user_id: @user.id, anonymous: false, published_at: @range })
                       .where.not(verse_start: nil)
                       .group(:book, :chapter, :verse_start, :verse_end)
                       .order(Arel.sql("count(*) desc")).limit(6)
                       .pluck(:book, :chapter, :verse_start, :verse_end)
                       .filter_map { |book, chapter, from, to| Scripture::Reference.build(Scripture::Canon[book], chapter, from, to) }
    end

    def verse_for(ref)
      rows = ScriptureVerse.at(ref).where(translation: ScriptureVerse::PRIMARY).order(:verse).pluck(:text)
      text = rows.any? ? rows.join(" ").squish : FALLBACK[ref.plain]
      Verse.new(reference: ref.to_s, text: text) if text
    end
  end
end
