# frozen_string_literal: true

require "test_helper"

# Admin → Outreach: founder invitations to organisations, one at a time, with
# a tracked start link, an opt-out, and a 30-day guard against repeats.
class AdminOutreachTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper

  setup do
    @admin = create_member("outreach_admin", role: :admin)
    @member = create_member("outreach_member")
  end

  def make_invite(email: "pastor@gracechapel.example", **attrs)
    OutreachInvite.create!({ organisation_name: "Grace Chapel", contact_name: "Pastor Ade", email: email, kind: :church,
                             subject: "A free private community for Grace Chapel on Brethreign",
                             body: "Dear Pastor Ade,\nStart here: {{invite_link}}", sent_by: @admin }.merge(attrs))
  end

  test "only admins can reach outreach" do
    sign_in @member
    get admin_outreach_invites_path
    assert_redirected_to root_path
    post admin_outreach_invites_path, params: { outreach_invite: { organisation_name: "X", email: "x@example.com", subject: "s", body: "b" } }
    assert_equal 0, OutreachInvite.count
  end

  test "the new form is prefilled with the founder's template" do
    sign_in @admin
    get new_admin_outreach_invite_path
    assert_response :success
    assert_select "input[name='outreach_invite[subject]'][value=?]", "A free private community for [Organisation] on Brethreign"
    assert_select "textarea[name='outreach_invite[body]']", text: /Dear \[Name\],.*\{\{invite_link\}\}/m
    assert_select "[data-controller=outreach-template]"
  end

  test "saving shows a preview; sending queues the email with the tracked and opt-out links" do
    sign_in @admin
    post admin_outreach_invites_path, params: { outreach_invite: { organisation_name: "Grace Chapel", contact_name: "Pastor Ade",
      email: "Pastor@GraceChapel.example", kind: "church", subject: "Hello Grace Chapel", body: "Dear Pastor Ade,\nStart: {{invite_link}}" } }
    invite = OutreachInvite.last
    assert_redirected_to admin_outreach_invite_path(invite)
    assert_equal "pastor@gracechapel.example", invite.email
    assert invite.draft?

    follow_redirect!
    assert_select "div", text: %r{/start/#{invite.token}}

    assert_enqueued_with(job: OutreachDeliveryJob) { post send_now_admin_outreach_invite_path(invite) }
    assert invite.reload.queued?

    perform_enqueued_jobs
    assert invite.reload.sent?
    mail = ActionMailer::Base.deliveries.last
    assert_equal [ "pastor@gracechapel.example" ], mail.to
    assert_equal [ @admin.email ], mail.reply_to
    assert_equal "Hello Grace Chapel", mail.subject
    [ mail.html_part.body.to_s, mail.text_part.body.to_s ].each do |part|
      assert_includes part, "/start/#{invite.token}"
      assert_includes part, "/outreach/opt-out/#{invite.token}"
      assert_not_includes part, "{{invite_link}}"
    end
    assert_includes mail.html_part.body.to_s, "/outreach/bring-your-community.jpg"
  end

  test "what the admin types is escaped in the email" do
    invite = make_invite(body: "Hi <script>alert(1)</script> & welcome {{invite_link}}")
    mail = OutreachMailer.with(invite: invite).invite
    html = mail.html_part.body.to_s
    assert_not_includes html, "<script>"
    assert_includes html, "&lt;script&gt;"
  end

  test "opted-out addresses are never sent to" do
    sign_in @admin
    invite = make_invite
    OutreachOptOut.create!(email: "PASTOR@gracechapel.example")
    assert_no_enqueued_jobs(only: OutreachDeliveryJob) { post send_now_admin_outreach_invite_path(invite) }
    assert invite.reload.draft?
    assert_match(/asked not to be emailed/, flash[:alert])
  end

  test "the same address can't be sent twice in 30 days without saying so" do
    sign_in @admin
    make_invite(status: :sent, sent_at: 3.days.ago)
    again = make_invite
    assert_no_enqueued_jobs(only: OutreachDeliveryJob) { post send_now_admin_outreach_invite_path(again) }
    assert_match(/last 30 days/, flash[:alert])

    assert_enqueued_with(job: OutreachDeliveryJob) { post send_now_admin_outreach_invite_path(again), params: { send_again: "1" } }
  end

  test "a sent invitation can't be sent or edited again" do
    sign_in @admin
    invite = make_invite(status: :sent, sent_at: 1.day.ago)
    assert_no_enqueued_jobs(only: OutreachDeliveryJob) { post send_now_admin_outreach_invite_path(invite) }
    patch admin_outreach_invite_path(invite), params: { outreach_invite: { subject: "Changed" } }
    assert_not_equal "Changed", invite.reload.subject
  end

  test "the opt-out link asks first, then records it" do
    invite = make_invite
    get outreach_opt_out_path(token: invite.token)
    assert_response :success
    assert_not OutreachOptOut.opted_out?(invite.email)
    post outreach_opt_out_path(token: invite.token)
    assert OutreachOptOut.opted_out?(invite.email)
    post outreach_opt_out_path(token: invite.token) # twice is fine
    assert_equal 1, OutreachOptOut.count
  end

  test "the start link takes a newcomer to sign up, then a community they create is credited" do
    invite = make_invite(status: :sent, sent_at: 1.day.ago)
    get outreach_start_path(token: invite.token)
    assert_redirected_to new_user_registration_path
    assert invite.reload.clicked_at.present?

    sign_in @member
    get outreach_start_path(token: invite.token)
    assert_redirected_to communities_path
    post communities_path, params: { community: { name: "Grace Chapel Youth", kind: "church" } }
    community = Community.find_by!(name: "Grace Chapel Youth")
    assert_equal community.id, invite.reload.community_id

    sign_in @admin
    get admin_outreach_invites_path
    assert_select "a[href=?]", community_path(community), text: /Community created/
  end

  test "an unknown start token just goes to communities" do
    get outreach_start_path(token: "nope")
    assert_redirected_to communities_path
  end

  test "super admins get the share panel with their own tracked link; plain admins don't" do
    boss = create_member("outreach_boss", role: :super_admin)
    sign_in boss
    get admin_outreach_invites_path
    link = OutreachInvite.find_by!(sent_by: boss, founder_link: true)
    assert link.by_link?
    assert_select "section.outreach-panel", text: /Invite an organisation/
    assert_select ".outreach-link", text: link.start_url
    assert_select "a.outreach-wa[href*=?]", ERB::Util.url_encode(link.start_url)
    assert_select "[data-outreach-share-text-value*=?]", "/start/#{link.token}"
    assert_select "a[href='/outreach/bring-your-community.jpg'][download]"
    get admin_outreach_invites_path # reused, not duplicated
    assert_equal 1, OutreachInvite.where(sent_by: boss, founder_link: true).count

    sign_in @admin
    get admin_outreach_invites_path
    assert_select "section.outreach-panel", count: 0
    post create_link_admin_outreach_invites_path, params: { outreach_invite: { organisation_name: "Nope" } }
    assert_not OutreachInvite.exists?(organisation_name: "Nope")
  end

  test "a link for one organisation is tracked, listed and has its own share buttons" do
    boss = create_member("outreach_linker", role: :super_admin)
    sign_in boss
    post create_link_admin_outreach_invites_path, params: { outreach_invite: { organisation_name: "Northvale Logistics", contact_name: "Mrs Johnson", kind: "workplace" } }
    link = OutreachInvite.find_by!(organisation_name: "Northvale Logistics")
    assert link.by_link?
    assert_nil link.email
    assert_redirected_to admin_outreach_invites_path(made: link.id, anchor: "made-link")
    follow_redirect!
    assert_select "#made-link", text: /Northvale Logistics/
    assert_select "#made-link [data-outreach-share-text-value*=?]", "Hello Mrs Johnson"
    assert_includes link.share_text, link.start_url
    assert_includes link.share_text, "Northvale Logistics"
    assert_includes link.linkedin_text, link.start_url
    assert_select ".fc-cms-row", text: /Northvale Logistics.*Shared link/m
  end

  test "communities started from the founder's reusable link are all counted" do
    boss = create_member("outreach_counter", role: :super_admin)
    link = OutreachInvite.founder_link_for(boss)
    sign_in @member
    get outreach_start_path(token: link.token)
    post communities_path, params: { community: { name: "First From Link", kind: "group" } }
    other = create_member("outreach_second")
    sign_in other
    get outreach_start_path(token: link.token)
    post communities_path, params: { community: { name: "Second From Link", kind: "friends" } }
    link.reload
    assert_equal 2, link.communities_count
    assert_equal Community.find_by!(name: "First From Link").id, link.community_id

    sign_in boss
    get admin_outreach_invites_path
    assert_select ".outreach-count b", text: "2"
  end
end
