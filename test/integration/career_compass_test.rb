# frozen_string_literal: true

require "test_helper"

# Career Compass: a green career path at a time, with free places to start,
# posted by its own page, never twice a day, in order.
class CareerCompassTest < ActiveSupport::TestCase
  setup do
    @owner = create_member("careers_founder")
    @owner.update_columns(role: User.roles[:super_admin])
    official = Page.create!(name: "Brethreign", handle: "brethreign", category: "community", created_by: @owner, staff_override: true)
    official.memberships.create!(user: @owner, role: :owner, status: :active, accepted_at: Time.current)
  end

  test "every path is complete, and every free resource is an https link" do
    assert_operator CareerCompass.paths.size, :>=, 10
    CareerCompass.paths.each do |c|
      %w[title field why work fit step].each { |k| assert c[k].present?, "#{c['title']} #{k}" }
      assert c["skills"].any? && c["roles"].any? && c["start"].any?
      c["start"].each { |name, url| assert name.present? && url.start_with?("https://"), "#{c['title']}: #{url}" }
    end
  end

  test "posts the next path from Career Compass, once a day, in order" do
    travel_to Time.zone.local(2026, 12, 2, 13) do
      post = CareerCompass.post!
      assert_equal "careercompass", post.page.handle
      assert_equal "Green career path: Cloud Security", post.title
      text = post.content.to_plain_text
      %w[Why\ it's\ still\ green Start\ free Job\ titles\ to\ search\ for Your\ first\ step].each { |s| assert_includes text, s }
      assert_includes post.content.body.to_html, %(href="https://skillbuilder.aws")
      assert_nil CareerCompass.post!
    end
    travel_to Time.zone.local(2026, 12, 5, 13) do
      assert_equal "Green career path: Governance, Risk and Compliance (GRC)", BotWriterJob.perform_now("careers").then { CareerCompass.posts.order(:created_at).last.title }
    end
  end
end
