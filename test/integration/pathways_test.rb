# frozen_string_literal: true

require "test_helper"

# Tech Bro: six pathways from beginner to job-ready with free resources;
# members tick off stages and earn Job-ready; Tech Bro posts a stage at a time.
class PathwaysTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup { @me = create_member("path_walker", welcomed_at: Time.current, tour_completed_at: Time.current) }

  test "six complete pathways, every resource an https link" do
    assert_equal 6, Pathways.all.size
    Pathways.all.each do |p|
      assert_equal 4, p.stages.size, p.slug
      assert p.roles.any? && p.why.present? && p.months.present?
      p.stages.each do |s|
        assert s.goal.present? && s.resources.any?, "#{p.slug} stage #{s.number}"
        s.resources.each { |r| assert r.url.start_with?("https://") && r.note.present?, "#{p.slug}: #{r.url}" }
      end
    end
  end

  test "anyone can read the pathways" do
    get pathways_path
    assert_response :success
    assert_select "[data-testid=pathway-cyber-security]", text: /Cyber Security/
    get pathway_path("cyber-security")
    assert_response :success
    assert_select ".tb-stage", 4
    assert_select ".tb-resources a[href='https://www.netacad.com/courses/introduction-to-cybersecurity']"
    get pathway_path("no-such-path")
    assert_response :not_found
  end

  test "members tick off stages, untick them, and finishing all four earns Job-ready" do
    sign_in @me
    1.upto(4) { |n| post pathway_stage_path("data-ai", n) }
    assert_equal [ 1, 2, 3, 4 ], Pathways.done_stages(@me, "data-ai")
    assert UserBadge.exists?(user: @me, slug: "job_ready")
    post pathway_stage_path("data-ai", 4)
    assert_equal [ 1, 2, 3 ], Pathways.done_stages(@me, "data-ai")
    get pathway_path("data-ai")
    assert_select ".tb-stage.is-done", 3
  end

  test "Tech Bro posts a stage at a time, across the fields" do
    owner = create_member("techbro_founder")
    owner.update_columns(role: User.roles[:super_admin])
    official = Page.create!(name: "Brethreign", handle: "brethreign", category: "community", created_by: owner, staff_override: true)
    official.memberships.create!(user: owner, role: :owner, status: :active, accepted_at: Time.current)
    travel_to Time.zone.local(2026, 12, 2, 15) do
      post = TechBro.post!
      assert_equal "techbro", post.page.handle
      assert_equal "Software Engineering · Stage 1: Foundations", post.title
      assert_includes post.content.body.to_html, "https://cs50.harvard.edu/x/"
      assert_includes post.content.to_plain_text, "brethreign.com/pathways/software-engineering"
      assert_nil TechBro.post!
    end
    travel_to Time.zone.local(2026, 12, 4, 15) do
      assert_equal "Cyber Security · Stage 1: Foundations", TechBro.post!.title
    end
  end
end
