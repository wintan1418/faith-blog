# frozen_string_literal: true

require "test_helper"

# Brethreign's welcome to a claimed page: a post from the official page, an
# alert to its managers and a note from the founder in the owner's inbox.
class PageWelcomeTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper

  setup do
    ENV["AI_MODERATION_STUB"] = "1"
    @boss = create_member("welcome_boss", role: :super_admin)
    @official = Page.new(handle: OfficialPage::HANDLE, created_by: @boss, name: "Brethreign", category: "media",
                         status: :active, verified_at: Time.current, verified_by: @boss, verification_status: :approved,
                         staff_override: true)
    @official.save!
    @official.memberships.create!(user: @boss, role: :owner, status: :active, accepted_at: Time.current)

    prep = PagePreparation.new(prepared_by: @boss, leader_name: "Harry Bryans",
                               page_attrs: { name: "Growing Faith Together", handle: "growingfaith", category: "ministry",
                                             tagline: "Growing faith across generations" },
                               drafts: [ { text: "Free Advent Poster Pack for your family" } ])
    assert prep.save
    @page = prep.page
    @claim = prep.claim
    @harry = create_member("harry_b")
  end

  test "claiming a page sends the welcome: a public post, an alert and an inbox note" do
    perform_enqueued_jobs { @claim.claim!(@harry) }

    post = @official.posts.order(:id).last
    assert_equal "Welcome, Growing Faith Together", post.title
    assert_equal "published", post.status
    assert_includes post.content.to_s, "/p/growingfaith"
    assert_includes post.content.to_plain_text, "Growing faith across generations"

    alert = @harry.notifications.where(notification_type: :page_welcomed).sole
    assert_equal @page, alert.notifiable
    assert_match(/Welcome to Brethreign! .Growing Faith Together. is live and ready for your first post/, alert.message)

    note = Conversation.between(@boss, @harry).messages.order(:id).last
    assert_equal @boss, note.sender
    assert note.body.start_with?("Hi Harry,"), "greets the leader by the name the page was prepared for"
    assert_includes note.body, "Welcome to Brethreign"
    assert_includes note.body, "Growing Faith Together"
    assert_includes note.body, "/p/growingfaith"
    assert_includes note.body, "waiting as drafts"
    assert @page.reload.welcomed_at
  end

  test "a page is welcomed once" do
    perform_enqueued_jobs { @claim.claim!(@harry) }

    assert_no_difference [ -> { @official.posts.count }, -> { Notification.count }, -> { Message.count } ] do
      assert_not PageWelcome.deliver(@page.reload)
    end
  end

  test "a page nobody has claimed yet isn't welcomed" do
    assert_not PageWelcome.deliver(@page)
    assert_nil @page.reload.welcomed_at
    assert_equal 0, @official.posts.count
  end

  test "a super admin can send the welcome to a page claimed before this existed" do
    @claim.claim!(@harry) # the job isn't run: as if the page was claimed earlier
    sign_in @boss

    get admin_prepared_page_path(@page)
    assert_select "[data-testid=welcome-panel] form[action=?]", welcome_admin_prepared_page_path(@page)

    assert_difference -> { @official.posts.count }, 1 do
      post welcome_admin_prepared_page_path(@page)
    end
    assert_redirected_to admin_prepared_page_path(@page)

    post welcome_admin_prepared_page_path(@page)
    assert_equal "This page has already been welcomed.", flash[:alert]

    get admin_prepared_page_path(@page)
    assert_select "[data-testid=welcome-panel]", text: /Sent on/
    assert_select "[data-testid=welcome-panel] form", count: 0
  end

  test "only super admins can send it" do
    @claim.claim!(@harry)
    sign_in @harry

    assert_no_difference -> { @official.posts.count } do
      post welcome_admin_prepared_page_path(@page)
    end
    assert_nil @page.reload.welcomed_at
  end
end
