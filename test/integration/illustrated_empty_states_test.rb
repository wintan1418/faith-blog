# frozen_string_literal: true

require "test_helper"

# Empty screens get a small illustration and one clear next step.
class IllustratedEmptyStatesTest < ActionDispatch::IntegrationTest
  setup do
    ENV["AI_MODERATION_STUB"] = "1"
    @member = create_member("esmember")
    sign_in @member
  end

  def empty(testid)
    Nokogiri::HTML(response.body).at_css("[data-testid=#{testid}]")
  end

  test "saved" do
    get bookmarks_path
    box = empty("empty-saved")
    assert box.at_css("svg.es-art--bookmark")
    assert_includes box.text, "Nothing saved yet"
    assert box.at_css("a[href='#{feed_path}']")
  end

  test "inbox" do
    get conversations_path
    box = empty("empty-inbox")
    assert box.at_css("svg.es-art--plane")
    assert box.at_css("a[href='#{new_conversation_path}']")
  end

  test "notifications" do
    @member.notifications.delete_all if @member.respond_to?(:notifications)
    get notifications_path
    box = empty("empty-notifications")
    assert box.at_css("svg.es-art--bell")
    assert box.at_css("a[href='#{people_path}']")
  end

  test "people search with no match" do
    get people_path(q: "zzzz-nobody-qqqq")
    box = empty("empty-people")
    assert box.at_css("svg.es-art--search")
    assert box.at_css("a[href='#{people_path}']")
  end

  test "the art helper falls back to the breath picture and never takes input" do
    helper = ApplicationController.helpers
    assert_includes helper.empty_state_art(:window), "es-art--window"
    assert_includes helper.empty_state_art("<script>"), "es-art--breath"
  end
end
