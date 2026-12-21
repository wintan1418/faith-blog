# frozen_string_literal: true

require "test_helper"

# Brethreign Team staff: a badge by their name, and only the staff tools in the
# admin console (Moderation, Reports, Testimonials), plus the areas the
# founder gives each of them (social media, the Toons studio). Never reels.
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

  test "team members get Moderation, Reports and Testimonials, but no reels and nothing else in the console" do
    @worker.update!(staff: true)
    sign_in @worker

    get admin_moderation_reviews_path
    assert_response :success
    assert_select ".admin-side-link", text: /Moderation/
    assert_select ".admin-side-link", text: /Users/, count: 0
    get admin_reports_path
    assert_response :success
    get admin_testimonials_path
    assert_response :success
    assert_select ".admin-side-link", text: /Testimonials/
    assert_not Reel.can_post?(@worker)
    get new_reel_path
    assert_redirected_to reels_path

    [ admin_root_path, admin_users_path, admin_broadcasts_path, admin_giving_gifts_path,
      admin_celebrations_path, admin_trailer_path, admin_toons_path ].each do |path|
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

  test "the social media area opens the social pages, and nothing more" do
    @worker.update!(staff: true, staff_areas: [ "social" ])
    sign_in @worker
    [ admin_trailer_path, admin_celebrations_path, admin_golden_breaths_path, admin_friday_nights_path,
      admin_announcements_path, admin_search_insights_path, admin_feedback_campaigns_path ].each do |path|
      get path
      assert_response :success, "#{path} should be open to the social media person"
    end
    assert_select ".admin-side-link", text: /Celebrations/
    assert_select ".admin-side-link", text: /Toons studio/, count: 0
    get admin_toons_path
    assert_redirected_to root_path
    get admin_users_path
    assert_redirected_to root_path
  end

  test "the founder sets a team member's areas; taking them off the team clears them" do
    @worker.update!(staff: true)
    sign_in @founder
    patch staff_areas_admin_user_path(@worker), params: { staff_areas: [ "", "toons", "made-up" ] }
    assert_equal [ "toons" ], @worker.reload.staff_areas
    patch staff_admin_user_path(@worker), params: { staff: false }
    assert_equal [], @worker.reload.staff_areas

    sign_in make(role: :admin)
    patch staff_areas_admin_user_path(@member), params: { staff_areas: [ "social" ] }
    assert_equal [], @member.reload.staff_areas
  end

  test "the work space welcomes them and shows only their own areas" do
    @worker.update!(staff: true, staff_areas: [ "toons" ])
    sign_in @worker
    get feed_path
    assert_select "a[href=?]", admin_team_path
    get admin_team_path
    assert_response :success
    assert_select "[data-testid=team-hello]", text: /Welcome, #{@worker.display_name}/
    %w[moderation reports testimonials toons].each { |key| assert_select "[data-testid=team-card-#{key}]" }
    assert_select "[data-testid=team-card-social]", count: 0

    @worker.update_column(:staff_areas, [ "social" ]) # rubocop:disable Rails/SkipsModelValidations
    get admin_team_path
    assert_select "[data-testid=team-card-social] a[href=?]", admin_celebrations_path
    assert_select "[data-testid=team-card-toons]", count: 0

    sign_in @member
    get admin_team_path
    assert_redirected_to root_path
  end
end
