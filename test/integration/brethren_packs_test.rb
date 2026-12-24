# frozen_string_literal: true

require "test_helper"

class BrethrenPacksTest < ActionDispatch::IntegrationTest
  setup do
    @owner = create_member("pack_owner")
    @ada = create_member("ada_pack")
    @ben = create_member("ben_pack")
    @cara = create_member("cara_pack")
    @newcomer = create_member("new_pack_fan")
  end

  def pack_with(*people, title: "Founders in the US")
    BrethrenPack.create!(user: @owner, title: title).tap do |pack|
      people.each { |person| pack.add_person(person) }
    end
  end

  test "a member makes a pack, adds people and shares the page" do
    sign_in @owner
    post packs_path, params: { brethren_pack: { title: "Designers in Lagos", description: "Good eyes." } }
    pack = BrethrenPack.last
    assert_redirected_to edit_pack_path(pack)

    @owner.follow(@ada)
    get edit_pack_path(pack)
    assert_select ".bpk-person-name", text: @ada.display_name

    post add_member_pack_path(pack, user_id: @ada.id)
    post add_member_pack_path(pack, user_id: @ben.id)
    assert_equal [ @ada, @ben ], pack.reload.members.to_a
    assert_equal 2, pack.members_count

    sign_out @owner
    get pack_path(pack)
    assert_response :success
    assert_select "h1", "Designers in Lagos"
    assert_select ".bpk-person", 2
    assert_select "a.bpk-follow-all", text: "Join to follow all"
  end

  test "follow all follows everyone the viewer can see, once" do
    pack = pack_with(@ada, @ben, @cara, @newcomer)
    sign_in @newcomer

    get pack_path(pack)
    assert_select "button.bpk-follow-all", text: /Follow all 3/

    post follow_all_pack_path(pack)
    assert_redirected_to pack_path(pack)
    assert_equal [ @ada, @ben, @cara ].map(&:id).sort, @newcomer.following.pluck(:id).sort

    follow_redirect!
    assert_select ".bpk-done", text: /You follow everyone here/
  end

  test "private profiles, minors and blocked people are left out" do
    @ben.profile.update!(public_profile: false)
    @cara.profile.update!(birth_year: Date.current.year - 15)
    pack = pack_with(@ada, @ben, @cara)

    assert_equal [ @ada ], pack.reload.members.to_a
    assert_includes pack.errors.full_messages, "That person can't be added to a pack."

    MessageBlock.create!(blocker: @ada, blocked: @newcomer)
    sign_in @newcomer
    get pack_path(pack)
    assert_select ".bpk-person", 0
    post follow_all_pack_path(pack)
    assert_not @newcomer.following?(@ada)
  end

  test "a profile that turns private drops out of packs it is in" do
    pack = pack_with(@ada, @ben)
    @ben.profile.update!(public_profile: false)

    get pack_path(pack)
    assert_select ".bpk-person-name", text: @ada.display_name
    assert_select ".bpk-person-name", text: @ben.display_name, count: 0
  end

  test "only the owner edits; a member can leave" do
    pack = pack_with(@ada, @ben)

    sign_in @ada
    get edit_pack_path(pack)
    assert_redirected_to pack_path(pack)
    patch pack_path(pack), params: { brethren_pack: { title: "Mine now" } }
    assert_equal "Founders in the US", pack.reload.title
    delete remove_member_pack_path(pack, user_id: @ben.id)
    assert_includes pack.reload.members, @ben

    delete remove_member_pack_path(pack, user_id: @ada.id)
    assert_not_includes pack.reload.members, @ada
    assert_equal 1, pack.members_count
  end

  test "rude titles are refused and a pack holds up to fifty" do
    pack = BrethrenPack.new(user: @owner, title: "Bunch of b!tches")
    assert_not pack.valid?

    pack = pack_with(title: "Big one")
    stub_const_max(1) do
      assert pack.add_person(@ada)
      assert_nil pack.add_person(@ben)
      assert_match "up to 1 people", pack.errors.full_messages.first
    end
  end

  test "People shows packs with a few people in, and admins can feature one" do
    small = pack_with(@ada, title: "Too small")
    big = pack_with(@ada, @ben, @cara, title: "Kingdom builders")

    sign_in @newcomer
    get people_path
    assert_select ".bpk-strip .bpk-card-title", text: "Kingdom builders"
    assert_select ".bpk-strip .bpk-card-title", text: "Too small", count: 0
    assert_select ".bpk-strip a.bpk-make[href='#{new_pack_path}']"

    patch feature_pack_path(big)
    assert_nil big.reload.featured_at

    admin = create_member("pack_admin", role: :admin)
    sign_in admin
    patch feature_pack_path(big)
    assert big.reload.featured?
    get packs_path
    assert_select ".bpk-grid .bpk-card-title", text: "Kingdom builders"
    assert_not small.featured?
  end

  private

  def stub_const_max(value)
    original = BrethrenPack::MAX_MEMBERS
    BrethrenPack.send(:remove_const, :MAX_MEMBERS)
    BrethrenPack.const_set(:MAX_MEMBERS, value)
    yield
  ensure
    BrethrenPack.send(:remove_const, :MAX_MEMBERS)
    BrethrenPack.const_set(:MAX_MEMBERS, original)
  end
end
