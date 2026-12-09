# frozen_string_literal: true

require "test_helper"

class PageClaimTest < ActiveSupport::TestCase
  setup do
    @boss = create_member("claim_boss", role: :super_admin)
    @harry = create_member("claim_harry")
    prep = PagePreparation.new(prepared_by: @boss, leader_name: "Harry Bryans",
                               page_attrs: { name: "Growing Faith Together", handle: "growingfaith", category: "ministry",
                                             tagline: "Faith across generations" },
                               drafts: [ { text: "Free Advent Poster Pack for your family 🎄" } ])
    assert prep.save, prep.page.errors.full_messages.to_sentence
    @page = prep.page
    @claim = prep.claim
  end

  test "preparing makes a hidden page, a draft that can't publish, and a 30-day link" do
    assert @page.prepared?
    assert_not Page.listed.exists?(@page.id)
    assert @page.owner?(@boss)
    assert_equal 1, @page.waiting_drafts.count
    assert_operator @claim.token.length, :>=, 24
    assert_in_delta 30.days.from_now, @claim.expires_at, 60
    assert_equal :prepared, @claim.state

    draft = @page.waiting_drafts.first
    assert_not draft.update(status: :published)
    assert_match "hasn't been claimed", draft.errors.full_messages.to_sentence
  end

  test "claiming hands over ownership, keeps the helper as admin, and makes the page public" do
    assert @claim.claim!(@harry)
    @page.reload
    assert @page.active?
    assert @page.owner?(@harry)
    assert_equal "admin", Page.find(@page.id).role_for(@boss)
    assert_equal [ @harry.id ], @page.waiting_drafts.pluck(:user_id).uniq
    assert @claim.reload.claimed?
    assert Notification.exists?(user: @boss, actor: @harry, notifiable: @page, notification_type: :page_claimed)
    assert @page.waiting_drafts.first.update(status: :published)
  end

  test "without keep_helper the preparer steps off the page" do
    @claim.update!(keep_helper: false)
    @claim.claim!(@harry)
    assert_nil Page.find(@page.id).role_for(@boss)
  end

  test "single use: a second claim is refused" do
    @claim.claim!(@harry)
    other = create_member("claim_other")
    error = assert_raises(PageClaim::NotClaimable) { @claim.reload.claim!(other) }
    assert_match "already been claimed", error.message
    assert @page.reload.owner?(@harry)
  end

  test "expired and revoked links can't be claimed" do
    @claim.update_column(:expires_at, 1.minute.ago)
    assert_equal :expired, @claim.state
    assert_raises(PageClaim::NotClaimable) { @claim.claim!(@harry) }

    fresh = PagePreparation.new_link!(@page, by: @boss)
    assert fresh.usable?
    fresh.revoke!
    assert_equal :revoked, fresh.state
    assert_raises(PageClaim::NotClaimable) { fresh.claim!(@harry) }
    assert @page.reload.prepared?
  end

  test "a new link switches the old one off" do
    fresh = PagePreparation.new_link!(@page, by: @boss)
    assert @claim.reload.revoked?
    assert fresh.usable?
    assert_equal "Harry Bryans", fresh.leader_name
  end

  test "the preparer can't claim their own page" do
    assert_raises(PageClaim::NotClaimable) { @claim.claim!(@boss) }
  end

  test "only super admins prepare pages" do
    assert_raises(ArgumentError) do
      PagePreparation.new(prepared_by: @harry, page_attrs: { name: "Nope Page", handle: "nopepage", category: "ministry" }, leader_name: "X").save
    end
  end
end
