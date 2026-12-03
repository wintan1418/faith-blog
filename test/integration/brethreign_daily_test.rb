# frozen_string_literal: true

require "test_helper"

class BrethreignDailyTest < ActionDispatch::IntegrationTest
  setup do
    @owner = create_member("daily_founder")
    @official = Page.create!(name: "Brethreign", handle: "brethreign", category: "community", created_by: @owner, staff_override: true)
    @official.memberships.create!(user: @owner, role: :owner, status: :active, accepted_at: Time.current)
  end

  test "every line is complete and short enough to fit the flyer" do
    assert_operator BrethreignDaily.entries.size, :>=, 30
    BrethreignDaily.entries.each do |e|
      assert e["strike"].present? && e["keep"].present?, e.inspect
      assert_operator e["strike"].length, :<=, 15, e["strike"]
      assert_operator e["keep"].length, :<=, 22, e["keep"]
      assert_operator e["lead"].to_s.length, :<=, 24, e["lead"]
    end
    BrethreignDaily.entries.each_index do |i|
      assert BrethreignDaily.flyer_path(i).exist?, "line #{i + 1} has no flyer: run bin/rails brethreign_daily:flyers"
    end
    titles = BrethreignDaily.entries.map { |e| BrethreignDaily.title_for(e) }
    assert_equal titles.size, titles.uniq.size
  end

  test "the title crosses out the old way" do
    title = BrethreignDaily.title_for("lead" => "On Brethreign we don't", "strike" => "doom scroll.", "keep" => "We life scroll.")
    assert_equal "On Brethreign we don't d̶o̶o̶m̶ ̶s̶c̶r̶o̶l̶l̶. We life scroll.", title
  end

  test "posts one flyer a day from the official page, then the next line" do
    travel_to Time.zone.local(2026, 12, 3, 8) do
      post = BrethreignDaily.post!
      assert_equal @official, post.page
      assert post.images.attached?
      assert_equal "image/jpeg", post.images.first.content_type
      assert_includes post.content.to_s, "<del>"
      assert_nil BrethreignDaily.post!
    end
    travel_to Time.zone.local(2026, 12, 4, 8) do
      assert_equal BrethreignDaily.title_for(BrethreignDaily.entries.second), BrethreignDaily.post!.title
    end
  end

  test "every flyer is a 1080x1350 picture" do
    BrethreignDaily.entries.each_index do |i|
      img = Vips::Image.new_from_file(BrethreignDaily.flyer_path(i).to_s)
      assert_equal [ 1080, 1350 ], [ img.width, img.height ], "flyer #{i + 1}"
    end
  end

  test "a line without its flyer is never posted" do
    BrethreignDaily.stub(:flyer_path, ->(_i) { Pathname.new("/nonexistent.jpg") }) do
      assert_nil BrethreignDaily.post!
    end
    assert_equal 0, BrethreignDaily.posts.count
  end
end
