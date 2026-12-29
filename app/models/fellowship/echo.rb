# frozen_string_literal: true

module Fellowship
  # What two answers have in common, for the Reveal: the words and phrases
  # both players used (stopwords ignored, light stemming so "abide" and
  # "abiding" meet), and where the key verse says them.
  #
  #   Echo.new(host_answer, guest_answer, verse).call
  #   # => { host: [[text, mark], ...], guest: [...], verse: [...],
  #   #      phrase: "Much fruit" or nil, shared: true/false }
  #
  # Each list is the text cut into pieces; mark is nil, "both" (in a shared
  # phrase), or in the verse "host"/"guest" for a phrase only one of them
  # quoted. Pieces, not offsets, so the page never has to count characters.
  class Echo
    STOPWORDS = %w[
      a about after again all also am an and any are as at be because been before being but by can could did
      do does doing dont down for from get gets got had has have having he her here hers him his how i id if
      im in into is it its ive just let lets like me more most my no nor not now of off on once only or other
      our ours out over own really same she should so some such than that thats the their theirs them then
      there these they this those through to too under until up us very was we were what when where which
      while who whom why will with would you your yours youre yourself
      ye thee thou thy thine unto hath doth shall shalt art wilt
      thing things way something even still one come comes came go goes going say says said think mean means feel
    ].to_set.freeze
    # Two-token phrases need a content word; a quote of this many tokens
    # counts on its own (for the verse marks: "and I in him").
    QUOTE_TOKENS = 3

    Token = Data.define(:stem, :start, :stop, :content)

    def self.stem(word)
      w = word.downcase.delete("'’")
      w = w.delete_suffix("s") if w.end_with?("s") && w.length > 3 && !w.end_with?("ss")
      w = w.sub(/(eth|est|ing|ed|e)\z/, "") if w.length > 4
      w
    end

    def self.tokens(text)
      text.to_s.to_enum(:scan, /[[:alpha:]][[:alpha:]'’]*/).map do
        m = Regexp.last_match
        word = m[0]
        Token.new(stem: stem(word), start: m.begin(0), stop: m.end(0),
                  content: !STOPWORDS.include?(word.downcase.delete("'’")))
      end
    end

    def initialize(host_text, guest_text, verse_text = "")
      @texts = { host: host_text.to_s, guest: guest_text.to_s, verse: verse_text.to_s }
      @tokens = @texts.transform_values { |t| self.class.tokens(t) }
    end

    def call
      host_runs = shared_runs(@tokens[:host], @tokens[:guest])
      guest_runs = shared_runs(@tokens[:guest], @tokens[:host])
      {
        host: pieces(:host, host_runs.map { |r| [ r, "both" ] }),
        guest: pieces(:guest, guest_runs.map { |r| [ r, "both" ] }),
        verse: pieces(:verse, verse_runs),
        phrase: lead_phrase(host_runs),
        shared: host_runs.any?
      }
    end

    private

    # Index ranges in `mine` of the longest runs also said in `theirs`,
    # trimmed of stopwords at either end, each with a content word.
    def shared_runs(mine, theirs, min_content: 1, min_tokens: 1)
      runs = []
      i = 0
      while i < mine.size
        length = longest_from(mine, i, theirs)
        if length.zero?
          i += 1
          next
        end
        run = trim(mine, i, i + length - 1)
        if run && run.size >= min_tokens && mine[run].count(&:content) >= min_content
          runs << run
        elsif run && min_content.zero? && length >= min_tokens
          runs << (i..(i + length - 1))
        end
        i += length
      end
      runs
    end

    # How many tokens from mine[i] also appear in a row somewhere in theirs.
    def longest_from(mine, i, theirs)
      best = 0
      theirs.each_index do |j|
        n = 0
        n += 1 while mine[i + n] && theirs[j + n] && mine[i + n].stem == theirs[j + n].stem
        best = n if n > best
      end
      best
    end

    def trim(tokens, from, to)
      from += 1 while from <= to && !tokens[from].content
      to -= 1 while to >= from && !tokens[to].content
      from <= to ? (from..to) : nil
    end

    # In the verse: what both answers echo, then any phrase one of them
    # quoted (a content pair, or QUOTE_TOKENS words in a row).
    def verse_runs
      verse = @tokens[:verse]
      both_stems = @tokens[:host].select(&:content).map(&:stem).to_set &
                   @tokens[:guest].select(&:content).map(&:stem).to_set
      marks = []
      taken = Set.new
      shared_runs(verse, @tokens[:host]).each do |run|
        sub = run.select { |k| both_stems.include?(verse[k].stem) }
        next if sub.empty?

        both = (sub.first..sub.last)
        # Stretch to the phrase both of them said, when they said one.
        marks << [ both, "both" ]
        taken.merge(both.to_a)
      end
      %i[host guest].each do |who|
        quoted(verse, @tokens[who]).each do |run|
          next if run.any? { |k| taken.include?(k) }

          marks << [ run, who.to_s ]
          taken.merge(run.to_a)
        end
      end
      marks.sort_by { |run, _| run.first }
    end

    def quoted(verse, answer)
      runs = []
      i = 0
      while i < verse.size
        length = longest_from(verse, i, answer)
        if length.zero?
          i += 1
          next
        end
        run = (i..(i + length - 1))
        content = verse[run].count(&:content)
        runs << run if length >= QUOTE_TOKENS || (length >= 2 && content >= 1 && trim(verse, run.first, run.last)&.size.to_i >= 2)
        i += length
      end
      runs
    end

    def pieces(key, marks)
      text = @texts[key]
      tokens = @tokens[key]
      out = []
      at = 0
      marks.sort_by { |run, _| run.first }.each do |run, mark|
        from = tokens[run.first].start
        to = tokens[run.last].stop
        next if from < at

        out << [ text[at...from], nil ] if from > at
        out << [ text[from...to], mark ]
        at = to
      end
      out << [ text[at..], nil ] if at < text.length
      out
    end

    # The longest phrase both said, as the host wrote it ("Much fruit").
    def lead_phrase(runs)
      run = runs.max_by { |r| [ @tokens[:host][r].count(&:content), r.size ] }
      return nil unless run

      phrase = @texts[:host][@tokens[:host][run.first].start...@tokens[:host][run.last].stop]
      phrase = phrase.squish
      return nil if phrase.length > 40

      phrase[0].upcase + phrase[1..]
    end
  end
end
