# frozen_string_literal: true

require "test_helper"

# Brethreign Team staff: a badge by their name, and only the staff tools in the
# admin console (Moderation, Reports, posting reels).
class BrethreignTeamTest < ActionDispatch::IntegrationTest
  def make(role: :member, **attrs)
    tag = SecureRandom.hex(4)
    User.create!(username: "u#{tag}", email: "u#{tag}@example.com", password: "password123",
                 password_confirmation: "password123", role: role, **attrs)
  end

  setup do
    @founder = make(role: :super_admin)
    @worker = make
    @member = make
  end

  test "the founder adds a worker to the team with a job title, and can take them off again" do
    sign_in @founder
    get admin_user_path(@worker)
    assert_select "h2", text: "Brethreign Team"

    patch staff_admin_user_path(@worker), params: { staff: true, staff_title: "Community Manager" }
    assert @worker.reload.staff?
    assert_equal "Community Manager", @worker.staff_title

    patch staff_admin_user_path(@worker), params: { staff: false }
    assert_not @worker.reload.staff?
    assert_nil @worker.staff_title
  end

  test "only a super admin can add someone to the team" do
    admin = make(role: :admin)
    sign_in admin
    patch staff_admin_user_path(@member), params: { staff: true }
    assert_not @member.reload.staff?
  end

  test "team members get Moderation, Reports and reels, but nothing else in the console" do
    @worker.update!(staff: true)
    sign_in @worker

    get admin_moderation_reviews_path
    assert_response :success
    assert_select ".admin-side-link", text: /Moderation/
    assert_select ".admin-side-link", text: /Users/, count: 0
    get admin_reports_path
    assert_response :success
    assert Reel.can_post?(@worker)

    [ admin_root_path, admin_users_path, admin_broadcasts_path, admin_giving_gifts_path ].each do |path|
      get path
      assert_redirected_to root_path, "#{path} should be closed to team members"
    end
  end

  test "ordinary members and suspended team members get none of it" do
    sign_in @member
    get admin_moderation_reviews_path
    assert_redirected_to root_path
    assert_not Reel.can_post?(@member)

    @worker.update!(staff: true, active: false)
    assert_not @worker.can_use_staff_tools?
  end

  test "the team badge shows on the profile with the job title" do
    @worker.update!(staff: true, staff_title: "Community Manager")
    get user_path(@worker.username)
    assert_select ".team-badge", text: /Community Manager/

    get user_path(@member.username)
    assert_select ".team-badge", count: 0
  end
end
