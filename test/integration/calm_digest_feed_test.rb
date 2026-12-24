# frozen_string_literal: true

require "test_helper"

# "You're all caught up" carries the calm digest when the network loved
# something today; without one it keeps its verse.
class CalmDigestFeedTest < ActionDispatch::IntegrationTest
  setup do
    ENV["AI_MODERATION_STUB"] = "1"
    @reader = create_member("cdfreader")
    @ada    = create_member("cdfada")
    @tim    = create_member("cdftim")
    @reader.active_follows.create!(following: @ada)
    @reader.update_column(:feed_seen_at, 2.hours.ago)
  end

  def breath(user, text, at:)
    Post.create!(user: user, content: text, status: :published, moderation_status: :approved, published_at: at)
  end

  test "the digest sits in the caught-up card, with network picks and suggestions marked" do
    breath(@tim, "Fresh since last visit", at: 30.minutes.ago)
    loved = breath(@tim, "A breath Ada loved", at: 5.hours.ago)
    Like.create!(user: @ada, likeable: loved)
    sign_in @reader

    get feed_path
    doc = Nokogiri::HTML(response.body)
    caught = doc.at_css("[data-testid=caught-up-fresh]")
    digest = caught.at_css("[data-testid=calm-digest]")
    assert digest, "the digest is inside the caught-up card"
    assert_includes digest.text, "Your network loved today"
    assert digest.at_css("a[href='#{post_path(loved)}']")
    assert_nil caught.at_css(".fu-caught-verse"), "the digest stands in for the verse"
  end

  test "no digest on a filtered feed or later pages" do
    breath(@tim, "Fresh since last visit", at: 30.minutes.ago)
    loved = breath(@tim, "Loved", at: 5.hours.ago)
    Like.create!(user: @ada, likeable: loved)
    sign_in @reader

    get feed_path(c: "people")
    assert_nil Nokogiri::HTML(response.body).at_css("[data-testid=calm-digest]")
  end
end
