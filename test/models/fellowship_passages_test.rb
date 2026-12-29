# frozen_string_literal: true

require "test_helper"
require "zlib"

# config/fellowship.yml: every passage is whole, every verse is the KJV word
# for word (against db/scripture/kjv.tsv.gz, the text the Bible reader uses),
# and the copy keeps the house rules.
class FellowshipPassagesTest < ActiveSupport::TestCase
  KJV = begin
    rows = {}
    Zlib::GzipReader.open(Rails.root.join("db/scripture/kjv.tsv.gz")) do |gz|
      gz.each_line do |line|
        book, chapter, verse, text = line.chomp.split("\t", 4)
        rows[[ book.to_i, chapter.to_i, verse.to_i ]] = text
      end
    end
    rows.freeze
  end

  test "at least 8 themes of at least 3 passages" do
    themes = Fellowship::Passages.themes
    assert_operator themes.size, :>=, 8
    themes.each { |t| assert_operator t.passages.size, :>=, 3, t.key }
    assert_equal Fellowship::Passages.all.size, Fellowship::Passages.all.map(&:id).uniq.size, "passage ids are unique"
  end

  test "every passage has text, a question, a takeaway and a key verse inside it" do
    Fellowship::Passages.all.each do |p|
      assert p.verses.any?, p.id
      p.verses.each { |v| assert v.text.present?, "#{p.id} verse #{v.n}" }
      assert_equal (p.first_verse..p.last_verse).to_a, p.verses.map(&:n), "#{p.id} verses run in order"
      assert p.question.present?, p.id
      assert p.question.end_with?("?"), "#{p.id} question is a question"
      assert p.takeaway.present?, p.id
      assert p.key_text.present?, "#{p.id} key verse #{p.key_verse} is in the passage"
      range = p.first_verse == p.last_verse ? p.first_verse.to_s : "#{p.first_verse}-#{p.last_verse}"
      assert p.reference.end_with?(" #{p.chapter}:#{range}"), "#{p.id} reference matches its verses"
    end
  end

  test "every verse is the KJV word for word" do
    Fellowship::Passages.all.each do |p|
      book = Scripture::Canon.find(p.book)
      assert book, "#{p.id}: #{p.book} is a book"
      assert_equal book.osis, p.osis, "#{p.id} osis"
      p.verses.each do |v|
        assert_equal KJV.fetch([ book.position, p.chapter, v.n ]), v.text, "#{p.reference} verse #{v.n}"
      end
    end
  end

  test "no em dashes anywhere in the copy" do
    raw = Rails.root.join("config/fellowship.yml").read
    refute_includes raw, "—"
    refute_includes raw, "–"
  end

  test "Surprise us picks three from different themes and skips what was just played" do
    ids = Fellowship::Passages.pick("surprise", random: Random.new(1))
    assert_equal 3, ids.size
    assert_equal 3, ids.map { |id| Fellowship::Passages.find(id).theme }.uniq.size
    skip = Fellowship::Passages.all.first(20).map(&:id)
    refute (Fellowship::Passages.pick("surprise", skip: skip, random: Random.new(2)) & skip).any?
    assert_equal Fellowship::Passages.theme("peace").passages.map(&:id), Fellowship::Passages.pick("peace")
  end
end
