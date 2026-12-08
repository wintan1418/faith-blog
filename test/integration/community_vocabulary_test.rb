# frozen_string_literal: true

require "test_helper"

# A community's shared list: prayer wording for churches, plain support
# wording for workplaces, campuses, families, friends and groups.
class CommunityVocabularyTest < ActionDispatch::IntegrationTest
  setup do
    @owner = create_member("vocab_owner")
    @friend = create_member("vocab_friend")
  end

  def community_of(kind)
    sign_in @owner
    post communities_path, params: { community: { name: "#{kind.capitalize} Crew", kind: kind } }
    c = Community.find_by!(name: "#{kind.capitalize} Crew")
    c.community_memberships.create!(user: @friend)
    c
  end

  test "a church keeps the prayer list" do
    c = community_of("church")
    get community_path(c, tab: "prayers")
    assert_select ".cm-tabs a, nav a", text: /Prayer list/
    assert_select "input[placeholder=?]", "What shall we carry?"
  end

  test "a workplace gets a support list, with no prayer words anywhere on the page" do
    c = community_of("workplace")
    post community_prayers_path(c), params: { community_prayer: { title: "Need a second pair of eyes on the deck" } }
    follow_redirect!
    assert_match "Support list", response.body
    assert_match "What could you use a hand with?", response.body
    assert_match "Count me in", response.body
    assert_match "Sorted ✓", response.body
    main = Nokogiri::HTML(response.body).css(".cm").text
    assert_no_match(/pray/i, main)

    sign_out @owner
    get community_invite_path(code: c.invite_code)
    assert_match "A shared list to help each other out", response.body
    assert_no_match(/prayer list/i, response.body)
  end

  test "notifications follow the community's wording" do
    church = community_of("church")
    post community_prayers_path(church), params: { community_prayer: { title: "Mum's surgery" } }
    church_note = @friend.notifications.where(notification_type: :community_prayer).last
    assert_match(/added a prayer/, church_note.message_text(emoji: false))

    work = Community.create!(name: "Ops Team", kind: "workplace", owner: @owner)
    work.community_memberships.create!(user: @owner, role: :owner)
    work.community_memberships.create!(user: @friend)
    post community_prayers_path(work), params: { community_prayer: { title: "Cover my Friday shift" } }
    note = @friend.notifications.where(notification_type: :community_prayer).order(:id).last
    text = note.message_text(emoji: false)
    assert_match(/added to the support list in/, text)
    assert_no_match(/pray/i, text)
    assert_equal "handshake", note.web_icon

    req = work.prayers.last
    post answered_community_prayer_path(work, req)
    done = @friend.notifications.where(notification_type: :community_prayer_answered).order(:id).last
    assert_match(/request in .* was sorted/, done.message_text(emoji: false))
  end
end
