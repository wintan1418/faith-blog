# frozen_string_literal: true

require "test_helper"

# Trello: "Read Chapter" on the feed's daily scripture said "Couldn't find".
# The verses were entered as "— Mark 9:23", so the button asked the Bible for
# a book called "— Mark".
class DailyVerseReadChapterTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    @me = create_member("verse_reader", tour_completed_at: Time.current, welcomed_at: Time.current)
    BibleVerse.update_all(active: false)
    @verse = BibleVerse.new(text: "placeholder", active: true)
    @verse.save!
    # As stored before this fix (save would now clean it).
    @verse.update_columns(text: "“If thou canst believe, all things are possible.”", reference: "— Mark 9:23")
    Rails.cache.clear
  end

  test "the Read chapter button opens the plain chapter" do
    sign_in @me
    get feed_path
    assert_response :success
    assert_select ".eg-today-read[data-reference=?]", "Mark 9"
    assert_select ".eg-today-ref", text: "Mark 9:23"
    assert_select ".eg-today-verse", text: "“If thou canst believe, all things are possible.”"
  end

  # bible-api.com is stubbed: the live call made this test 404 on CI whenever
  # the API was slow or rate-limited the runner. What matters here is that the
  # button's clean "Mark 9" is what gets looked up.
  test "that chapter loads in the Bible" do
    asked = []
    fetch = lambda do |reference|
      asked << reference
      { reference: "Mark 9", text: "And he said unto them…", verses: [ { chapter: 9, verse: 1, text: "And he said unto them…" } ],
        translation: "King James Version" }
    end

    sign_in @me
    ScriptureLookup.stub(:fetch, fetch) do
      get scripture_lookup_path(reference: "Mark 9"), headers: { "Accept" => "application/json" }
    end
    assert_response :success
    assert_equal [ "Mark 9" ], asked
    assert_equal "Mark 9", response.parsed_body["reference"]
  end

  test "new verses are saved clean" do
    v = BibleVerse.create!(text: "“For we walk by faith, not by sight.”", reference: " — 2 Corinthians 5:7", active: false)
    assert_equal [ "For we walk by faith, not by sight.", "2 Corinthians 5:7" ], [ v.text, v.reference ]
    assert_equal "2 Corinthians 5", BibleVerse.chapter_of(v.reference)
  end
end
