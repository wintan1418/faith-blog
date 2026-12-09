# frozen_string_literal: true

require "test_helper"

# The posts waiting on a page: the owner gets the publish card, a helper
# admin a one-line note, and visitors never see either.
class PageDraftsCardTest < ActionDispatch::IntegrationTest
  setup do
    ENV["AI_MODERATION_STUB"] = "1"
    @boss = create_member("drafts_boss", role: :super_admin)
    prep = PagePreparation.new(prepared_by: @boss, leader_name: "Harry Bryans",
                               page_attrs: { name: "Growing Faith Together", handle: "growingfaithcard", category: "ministry" },
                               drafts: [ { text: "Free Advent Poster Pack 🎄\n\nDownload it: https://example.org/advent" } ])
    assert prep.save
    @page = prep.page
    @harry = create_member("drafts_harry")
    prep.claim.claim!(@harry)
  end

  test "the owner sees the draft as a post with Publish, Edit and Discard" do
    sign_in @harry
    get org_page_path(@page)
    assert_select "[data-testid=page-drafts]" do
      assert_select ".pg-drafts-private", text: /Only page managers can see this/
      assert_select ".pg-draft-chip", text: "Draft"
      assert_select ".pg-draft-body a[href='https://example.org/advent']"
      assert_select "[data-testid=page-draft-publish]"
      assert_select "a", text: "Edit"
      assert_select ".pg-draft-discard"
    end
    assert_select "[data-testid=page-drafts-note]", false
  end

  test "a helper admin sees only a one-line note" do
    sign_in @boss
    get org_page_path(@page)
    assert_select "[data-testid=page-drafts]", false
    assert_select "[data-testid=page-drafts-note]", text: /Harry has 1 post waiting to publish/
  end

  test "visitors and followers see nothing" do
    get org_page_path(@page)
    assert_select "[data-testid=page-drafts]", false
    assert_select "[data-testid=page-drafts-note]", false
    assert_no_match "Advent Poster", response.body

    sign_in create_member("drafts_visitor")
    get org_page_path(@page)
    assert_select "[data-testid=page-drafts]", false
    assert_select "[data-testid=page-drafts-note]", false
  end
end
