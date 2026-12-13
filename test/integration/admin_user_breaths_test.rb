# frozen_string_literal: true

require "test_helper"

# Admins can open a member's breaths from the admin users pages.
class AdminUserBreathsTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    seen = { tour_completed_at: Time.current, welcomed_at: Time.current }
    @member = create_member("busy_writer", **seen)
    @admin = create_member("list_admin", **seen).tap { |u| u.update_columns(role: User.roles[:admin]) }
    @super = create_member("list_founder", **seen).tap { |u| u.update_columns(role: User.roles[:super_admin]) }
    @named = Post.create!(user: @member, title: "A named breath", content: "Out in the open", status: :published, moderation_status: :approved)
    @secret = Post.create!(user: @member, title: "A secret breath", content: "Quietly", status: :published, moderation_status: :approved, anonymous: true)
  end

  test "each breath is a link, with a page listing all of them" do
    sign_in @super
    get admin_user_path(@member)
    assert_select "a[data-testid=breath-link][href='#{post_path(@named)}']", /A named breath/
    assert_select "a[data-testid=all-breaths][href='#{breaths_admin_user_path(@member)}']"

    get breaths_admin_user_path(@member)
    assert_response :success
    assert_select "a[data-testid=breath-link]", 2
    assert_select "a[href='#{post_path(@secret)}']", /posted anonymously/

    get admin_users_path(q: "busy_writer")
    assert_select "a[href='#{breaths_admin_user_path(@member)}']", "Breaths"
  end

  test "an ordinary admin never learns which anonymous breaths are a member's" do
    sign_in @admin
    [ admin_user_path(@member), breaths_admin_user_path(@member) ].each do |path|
      get path
      assert_response :success
      assert_match "A named breath", response.body
      assert_no_match "A secret breath", response.body, "leaked on #{path}"
    end
  end

  test "members cannot open it" do
    sign_in @member
    get breaths_admin_user_path(@member)
    assert_not_equal 200, response.status
  end
end
