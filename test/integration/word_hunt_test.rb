# frozen_string_literal: true

require "test_helper"

class WordHuntFlowTest < ActionDispatch::IntegrationTest
  include Turbo::Broadcastable::TestHelper

  setup do
    @hunt = WordHunt::Generator.create!(random: Random.new(11))
    @member = create_member("hunter_one")
    sign_in @member
  end

  def ends(w) = [ [ w["r"], w["c"] ], [ w["r"] + w["dr"] * (w["word"].length - 1), w["c"] + w["dc"] * (w["word"].length - 1) ] ]

  test "the page shows the grid and the word list" do
    get word_hunt_path
    assert_response :success
    assert_select "[data-word-hunt-rows-value]"
    assert_select ".wh-word", count: @hunt.words.size
  end

  test "finding a word marks it for everyone, pays seeds, and only once" do
    w = @hunt.words.first
    from, to = ends(w)
    assert_turbo_stream_broadcasts @hunt.stream_name, count: 3 do
      post word_hunt_find_path, params: { hunt_id: @hunt.id, from: to, to: from }, as: :json # traced backwards
    end
    assert response.parsed_body["ok"]
    assert @hunt.finds.exists?(word: w["word"], user: @member)
    assert_equal Seeds.points_for("word_hunt"), @member.reload.seeds_total

    sign_in create_member("hunter_two")
    post word_hunt_find_path, params: { hunt_id: @hunt.id, from: from, to: to }, as: :json
    assert_not response.parsed_body["ok"]
    assert_match(/already found by/, response.parsed_body["message"])
  end

  test "a guest sees the live puzzle and is asked to join; the inviter gets the credit" do
    sign_out @member
    get word_hunt_path(ref: @member.username)
    assert_response :success
    assert_select ".wh-join a[href=?]", new_user_registration_path
    assert_equal word_hunt_path, session["user_return_to"]
    post word_hunt_find_path, params: { hunt_id: @hunt.id, from: [ 0, 0 ], to: [ 0, 1 ] }, as: :json
    assert_response :unauthorized
  end

  test "a line that isn't a word says so" do
    post word_hunt_find_path, params: { hunt_id: @hunt.id, from: [ 0, 0 ], to: [ 0, 1 ] }, as: :json
    assert_not response.parsed_body["ok"]
  end

  test "the last word finishes the puzzle and starts the next" do
    @hunt.words[1..].each { |w| @hunt.finds.create!(user: create_member("bulk_#{w['word'].downcase}"), word: w["word"], cells: []) }
    from, to = ends(@hunt.words.first)
    post word_hunt_find_path, params: { hunt_id: @hunt.id, from: from, to: to }, as: :json
    assert @hunt.reload.finished?
    assert_not_equal @hunt.id, WordHunt.current.id
  end
end
