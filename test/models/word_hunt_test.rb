# frozen_string_literal: true

require "test_helper"

class WordHuntTest < ActiveSupport::TestCase
  test "the generator hides words that really read out of the grid" do
    hunt = WordHunt::Generator.create!(random: Random.new(7))
    assert_equal 30, hunt.size
    assert_equal 30, hunt.rows.size
    assert hunt.rows.all? { |row| row.length == 30 }
    assert_operator hunt.words.size, :>=, 30
    hunt.words.each do |w|
      letters = w["word"].length.times.map { |i| hunt.letter_at(w["r"] + w["dr"] * i, w["c"] + w["dc"] * i) }.join
      assert_equal w["word"], letters
    end
  end

  test "a traced line reads either way, and only straight lines count" do
    hunt = WordHunt::Generator.create!(random: Random.new(3))
    w = hunt.words.first
    last = [ w["r"] + w["dr"] * (w["word"].length - 1), w["c"] + w["dc"] * (w["word"].length - 1) ]
    letters, = hunt.line([ w["r"], w["c"] ], last)
    assert_equal w["word"], hunt.word_for(letters)
    back, = hunt.line(last, [ w["r"], w["c"] ])
    assert_equal w["word"], hunt.word_for(back)
    assert_nil hunt.line([ 0, 0 ], [ 1, 2 ])
  end
end
