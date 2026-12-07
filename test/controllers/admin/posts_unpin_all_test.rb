# frozen_string_literal: true

require "test_helper"

# Admin → Posts lists every pinned breath and can unpin them all at once.
class Admin::PostsUnpinAllTest < ActionDispatch::IntegrationTest
  setup do
    @admin = create_member("pin_admin", role: :admin)
    author = create_member("pin_author")
    @pinned = 2.times.map { |i| Post.create!(user: author, title: "Pinned #{i}", content: "Pinned breath number #{i}", status: :published, featured: true) }
    @plain = Post.create!(user: author, title: "Plain", content: "A plain breath here", status: :published)
  end

  test "admins see the pinned breaths and can unpin them all" do
    sign_in @admin
    get admin_posts_path
    assert_select "[data-testid=admin-pinned] h2", text: /Pinned breaths \(2\)/
    assert_select "[data-testid=admin-pinned] li", count: 2

    assert_difference -> { ModerationLog.where(action: "unfeatured_post").count }, 2 do
      post unpin_all_admin_posts_path
    end
    assert_redirected_to admin_posts_path
    assert_equal 0, Post.where(featured: true).count
    assert_not @plain.reload.featured?
    follow_redirect!
    assert_select "[data-testid=admin-pinned]", text: /Nothing is pinned right now/
  end

  test "members can't unpin everything" do
    sign_in create_member("pin_member")
    post unpin_all_admin_posts_path
    assert_equal 2, Post.where(featured: true).count
  end
end
