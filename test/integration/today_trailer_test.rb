# frozen_string_literal: true

require "test_helper"

# Admin › Brethreign today: the day's best cards for a shareable video.
class TodayTrailerTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    @pass = SecureRandom.base58(16)
    @admin = User.create!(username: "trailer_admin", email: "trailer-admin@example.com", password: @pass, role: :admin)
    @member = User.create!(username: "trailer_member", email: "trailer-member@example.com", password: @pass)
    BibleVerse.create!(text: "He gives strength to the weary.", reference: "Isaiah 40:29", active: true)
  end

  def breath(content, **attrs)
    Post.create!(user: @member, content: content, status: :published, kind: :breath, moderation_status: :approved,
                 published_at: 1.hour.ago, **attrs)
  end

  test "admins get the day's verse, public breaths, film and numbers as cards" do
    loved = breath("Grateful for a quiet morning and a full heart today.", likes_count: 9)
    breath("Please pray for my mother in hospital this week.", anonymous: true)
    old = breath("An older breath that should not show up.")
    old.update_columns(published_at: 5.days.ago)

    sign_in @admin
    get admin_trailer_path
    assert_response :success
    data = JSON.parse(css_select("script[data-admin-trailer-target=data]").first.text)
    types = data["slides"].map { |s| s["type"] }
    assert_equal "verse", types.first
    assert_equal "stats", types.last
    breaths = data["slides"].select { |s| s["type"] == "breath" }
    assert_equal [ "breath-#{loved.id}" ], breaths.map { |s| s["id"] }, "anonymous and old breaths are left out"
    assert breaths.first.dig("data", "card", "qr").present?, "each breath carries its share card data"
    assert data["qr"].present?
    assert_select "input[name=slide][value=verse][checked]"
  end

  test "members can't open it" do
    sign_in @member
    get admin_trailer_path
    assert_response :redirect
  end
end
