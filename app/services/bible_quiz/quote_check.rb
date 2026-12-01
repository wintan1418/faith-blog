# frozen_string_literal: true

# Does the verse a question QUOTES really live where the question says?
# BibleQuiz::AnswerCheck trusts the question writer's `reference`; players
# kept reporting questions where that reference was itself wrong:
#
#   "But now are ye light in the Lord" marked Romans 13:12 (it's Ephesians 5:8)
#   "every idle word… day of judgment" with only Luke choices (it's Matthew 12:36)
#   "The just shall live by faith" — which book? (Romans, Galatians AND Hebrews)
#
# So we look the quoted words up in the KJV ourselves (BibleQuiz::PhraseCheck):
#
#   reference   the right choice is where the quote actually is; corrected when
#               one choice is that place, otherwise the question is :wrong
#   which_book  exactly one choice's book may contain the quote, or :wrong
#   fill_blank  the filled-in verse must be at the reference
#
# The explanation is replaced by the real KJV verse whenever it doesn't quote
# it (a player saw "shall find repentance" where 2 Chronicles 30:9 says
# "compassion"). Kinds we can't check, or a quote we can't find, are :unknown.
module BibleQuiz
  class QuoteCheck
    Result = Data.define(:status, :correct_index, :reference, :explanation, :reason)
    KINDS = %w[reference which_book fill_blank].freeze
    MIN_WORDS = 4

    def self.call(**kwargs) = new(**kwargs).call

    def initialize(kind:, prompt:, choices:, correct_index:, reference:, explanation: nil, phrases: nil)
      @kind = kind.to_s
      @prompt = prompt.to_s
      @choices = Array(choices).map(&:to_s)
      @correct = correct_index.to_i
      @reference = reference.to_s.strip
      @explanation = explanation.to_s
      @phrases = phrases
    end

    def call
      return unknown("kind not checked") unless KINDS.include?(@kind)
      return unknown("Bible text not loaded") unless @phrases || PhraseCheck.available?

      quote = quoted_text
      return unknown("no quote in the prompt") if quote.blank?

      found = located(quote)
      found = located_in_part(quote) if found.empty?
      return unknown("quote not found in the KJV") if found.empty?

      case @kind
      when "reference" then check_reference(found)
      when "which_book" then check_book(found)
      else check_fill_blank(found)
      end
    end

    private

    def phrases = @phrases ||= PhraseCheck.new(translations: [ "kjv" ])

    # The best-scoring KJV verses for the quote (all of them when it's
    # contained word for word in several places).
    def located(quote)
      all = phrases.matches(quote).select { |m| m.translation == "kjv" }
      return [] if all.empty?

      top = all.first.score
      all.select { |m| m.score >= top - 0.0001 }
    end

    def check_reference(found)
      return verified(found) if found.any? { |m| at?(marked, m) }
      # The words are in several places and none is the marked one: we can't
      # tell which the writer meant, so the question goes.
      return wrong("the quote is in #{found.map { |m| label(m) }.uniq.join(', ')}, not #{@reference}") if found.map { |m| [ m.book, m.chapter, m.verse ] }.uniq.size > 1

      hits = @choices.each_index.select { |i| (r = parse(@choices[i])) && found.any? { |m| at?(r, m) } }
      return wrong("the quote is #{label(found.first)}, not #{@reference}") unless hits.size == 1

      fixed(hits.first, @choices[hits.first], "the quote is #{label(found.first)}, not #{@reference}")
    end

    # A quote that runs across two verses ("…saying, What man of you, having
    # an hundred sheep…") matches neither whole: try its larger halves.
    def located_in_part(quote)
      words = quote.split
      return [] if words.size < MIN_WORDS * 3

      size = (words.size * 0.6).ceil
      [ words.last(size), words.first(size) ].each do |part|
        found = located(part.join(" "))
        return found if found.any?
      end
      []
    end

    def check_book(found)
      books = found.map(&:book).uniq
      hits = @choices.each_index.select { |i| (b = Scripture::Canon.find(@choices[i].sub(/\Athe\s+(book\s+of\s+)?/i, ""))) && books.include?(b.position) }
      return wrong("the quote is in #{books.map { |b| Scripture::Canon[b]&.name }.join(', ')}: #{hits.size} choices fit") unless hits.size == 1

      m = found.find { |f| Scripture::Canon[f.book]&.name == Scripture::Canon.find(@choices[hits.first].sub(/\Athe\s+(book\s+of\s+)?/i, ""))&.name } || found.first
      return verified([ m ]) if hits.first == @correct && at?(marked, m)

      fixed(hits.first, label(m), "the quote is #{label(m)}")
    end

    def check_fill_blank(found)
      return verified(found) if found.any? { |m| at?(marked, m) }

      wrong("the verse is #{label(found.first)}, not #{@reference}")
    end

    # ── results ────────────────────────────────────────────────────────────

    def verified(found)
      ref = marked ? @reference : label(found.first)
      Result.new(status: :ok, correct_index: @correct, reference: ref, explanation: explanation_for(ref), reason: nil)
    end

    def fixed(index, ref, why)
      Result.new(status: :fixed, correct_index: index, reference: ref, explanation: explanation_for(ref), reason: why)
    end

    def wrong(why) = Result.new(status: :wrong, correct_index: @correct, reference: @reference, explanation: @explanation, reason: why)
    def unknown(why) = Result.new(status: :unknown, correct_index: @correct, reference: @reference, explanation: @explanation, reason: why)

    # The question's own explanation when it really quotes the verse,
    # otherwise the KJV verse itself.
    def explanation_for(ref)
      parsed = parse(ref)
      text = parsed && ScriptureVerse.at(parsed).where(translation: "kjv").order(:verse).pluck(:text).join(" ")
      return @explanation if text.blank?

      verse = BibleQuizQuestion.normalize_text(text)
      own = BibleQuizQuestion.normalize_text(@explanation)
      quotes_it = own.include?(verse.first(60)) || (own.include?(verse) && verse.present?)
      quotes_it ? @explanation : "#{text} (#{ref})"
    end

    # ── helpers ────────────────────────────────────────────────────────────

    # fill_blank: the prompt with the blank filled by the marked answer.
    # Others: the longest quoted stretch ('…' or "…") of MIN_WORDS words or more.
    def quoted_text
      if @kind == "fill_blank"
        filled = @prompt.sub(/_{2,}|\[\s*blank\s*\]/i, @choices[@correct].to_s)
        return filled == @prompt ? nil : filled.gsub(/\A\W+|\W+\z/, "")
      end

      quotes = @prompt.scan(/["“]([^"”]+)["”]/).flatten
      quotes += @prompt.scan(/(?:\A|[\s(:,])['‘](.+?)['’](?=[\s?.,!:;)]|\z)/).flatten
      quotes.map { |q| q.gsub(/\.{2,}|…/, " ").strip }.select { |q| q.split.size >= MIN_WORDS }.max_by(&:size)
    end

    def marked = @marked ||= parse(@reference)

    def parse(text)
      Scripture::Reference.parse(text.to_s.strip) || Scripture::Reference.find_all(text.to_s).first
    rescue StandardError
      nil
    end

    def at?(ref, match)
      return false unless ref

      ref.book.position == match.book && ref.chapter == match.chapter &&
        (ref.verse_start.nil? || ref.verses.include?(match.verse))
    end

    def label(match) = "#{Scripture::Canon[match.book]&.name} #{match.chapter}:#{match.verse}"
  end
end
