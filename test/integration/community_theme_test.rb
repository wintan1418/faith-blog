# frozen_string_literal: true

require "test_helper"

# Each person picks how their community workspaces look and how large the
# words are. The choice is theirs alone and follows them to other devices.
class CommunityThemeTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    @owner, @member = %w[ct_owner ct_member].map do |name|
      create_member(name, welcomed_at: Time.current, tour_completed_at: Time.current)
    end
    @community = Community.create!(name: "Theme House", kind: :church, owner: @owner)
    @community.community_memberships.create!(user: @owner, role: :owner)
    @community.community_memberships.create!(user: @member, role: :member)
    sign_in @member
  end

  test "a new member starts on Evergreen at the standard size, with the picker in the menu" do
    get community_path(@community)
    assert_select ".csl.is-theme-evergreen.is-text-standard"
    assert_select "[data-testid=theme-picker] .csl-swatch", CommunityTheme::ALL.size
    assert_select "[data-testid=theme-picker] .csl-size", CommunityTheme::SIZES.size
    assert_select ".csl-swatch.is-evergreen.is-on"
    assert_select ".csl-size.is-standard.is-on"
  end

  test "picking a theme and a size is remembered for that person only" do
    patch community_theme_path, params: { theme: "midnight" }, headers: { "Accept" => "text/plain" }
    assert_response :no_content
    patch community_theme_path, params: { text_size: "xlarge" }, headers: { "Accept" => "text/plain" }
    assert_response :no_content
    assert_equal %w[midnight xlarge], @member.reload.values_at(:community_theme, :community_text_size)

    get community_path(@community)
    assert_select ".csl.is-theme-midnight.is-text-xlarge"

    sign_in @owner
    get community_path(@community)
    assert_select ".csl.is-theme-evergreen.is-text-standard"
  end

  test "without JavaScript the form saves and comes back" do
    patch community_theme_path, params: { theme: "ocean" }, headers: { "HTTP_REFERER" => community_url(@community) }
    assert_redirected_to community_url(@community)
    assert_equal "ocean", @member.reload.community_theme
  end

  test "unknown themes and sizes are turned away" do
    patch community_theme_path, params: { theme: "neon" }
    assert_response :unprocessable_content
    patch community_theme_path, params: { text_size: "huge" }
    assert_response :unprocessable_content
    patch community_theme_path
    assert_response :unprocessable_content
    assert_equal %w[evergreen standard], @member.reload.values_at(:community_theme, :community_text_size)
  end

  test "signed-out visitors can't set a theme" do
    sign_out @member
    patch community_theme_path, params: { theme: "ocean" }
    assert_response :redirect
  end

  test "the user model only keeps known choices" do
    @member.community_theme = "neon"
    @member.community_text_size = "huge"
    assert_not @member.valid?
    assert @member.errors.key?(:community_theme)
    assert @member.errors.key?(:community_text_size)
  end
end
