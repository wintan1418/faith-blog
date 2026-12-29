# frozen_string_literal: true

require "test_helper"

# What two Fellowship answers share: words and phrases both used, stopwords
# left out, and where the key verse says them.
class FellowshipEchoTest < ActiveSupport::TestCase
  VERSE = "I am the vine, ye are the branches: He that abideth in me, and I in him, the same bringeth forth much fruit: for without me ye can do nothing."

  def marked(pieces, mark = "both")
    pieces.select { |_, m| m == mark }.map(&:first)
  end

  test "a phrase both used is marked in both answers and the verse" do
    host = "Much fruit. And I don't have to strain for it, it comes from staying close to Him."
    guest = "He holds on too. That's where the much fruit comes from."
    echo = Fellowship::Echo.new(host, guest, VERSE).call

    assert echo[:shared]
    assert_equal "Much fruit", echo[:phrase]
    assert_equal [ "Much fruit" ], marked(echo[:host])
    assert_equal [ "much fruit" ], marked(echo[:guest])
    assert_includes marked(echo[:verse]), "much fruit"
    # The pieces put back together are the answer, untouched.
    assert_equal host, echo[:host].map(&:first).join
    assert_equal VERSE, echo[:verse].map(&:first).join
  end

  test "stopwords alone are never shared" do
    echo = Fellowship::Echo.new("It is what it is, and that is that.", "And so it is for me.", VERSE).call
    refute echo[:shared]
    assert_nil echo[:phrase]
    assert_empty marked(echo[:host])
  end

  test "light stemming lets abide and abiding meet" do
    echo = Fellowship::Echo.new("Abiding is the whole thing.", "I want to abide more.", VERSE).call
    assert echo[:shared]
    assert_equal [ "Abiding" ], marked(echo[:host])
    assert_equal [ "abide" ], marked(echo[:guest])
  end

  test "a line only one of them quoted is marked in the verse as theirs" do
    echo = Fellowship::Echo.new("Peace.", "He said and I in him, which surprised me.", VERSE).call
    assert_equal [ "and I in him" ], marked(echo[:verse], "guest")
    assert_empty marked(echo[:verse], "host")
  end

  test "blank answers share nothing" do
    echo = Fellowship::Echo.new("", nil, VERSE).call
    refute echo[:shared]
    assert_equal [], echo[:host]
  end
end
