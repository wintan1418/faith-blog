require "test_helper"

class ReshareTest < ActiveSupport::TestCase
  setup do
    @owner = create_member("page_runner")
    @page = Page.create!(name: "Did You Know?", handle: "dyk_test", category: "community", created_by: @owner, staff_override: true)
    @page.memberships.create!(user: @owner, role: :owner, status: :active, accepted_at: Time.current)
  end

  test "you can't repost your own breath" do
    own = Post.create!(user: @owner, title: "Mine", content: "My own words", status: :published, moderation_status: :approved)
    reshare = Reshare.new(user: @owner, post: own)
    assert_not reshare.valid?
    assert_includes reshare.errors[:base], "You cannot reshare your own post"
  end

  test "the person who runs a Page (or its bots) can repost the Page's posts" do
    page_post = Post.create!(user: @owner, page: @page, title: "A fact", content: "Honey never spoils.", status: :published, moderation_status: :approved)
    assert Reshare.new(user: @owner, post: page_post).valid?
    assert Reshare.new(user: create_member("a_reader"), post: page_post).valid?
  end
end
