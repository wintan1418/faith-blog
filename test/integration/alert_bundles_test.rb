# frozen_string_literal: true

require "test_helper"

# Several "X posted in <community>" alerts in a row fold into one row, and
# opening that row marks all of them read.
class AlertBundlesTest < ActionDispatch::IntegrationTest
  setup do
    @me = User.create!(username: "bundle_me", email: "bundle_me@example.com", password: "password123", password_confirmation: "password123")
    owner = User.create!(username: "bundle_owner", email: "bundle_owner@example.com", password: "password123", password_confirmation: "password123")
    @group = Community.create!(owner: owner, name: "Northwind")
    @posters = %w[ann ben cal].map do |n|
      User.create!(username: "bundle_#{n}", email: "bundle_#{n}@example.com", password: "password123", password_confirmation: "password123")
    end
    @alerts = @posters.map do |u|
      CommunityMembership.create!(community: @group, user: u)
      breath = CommunityBreath.create!(community: @group, user: u, body: "Hello from #{u.username}")
      Notification.where(user: @me, notifiable: breath).first ||
        Notification.create!(user: @me, actor: u, notifiable: breath, notification_type: :community_breath)
    end
  end

  test "posts in the same community share one row" do
    sign_in @me
    get notifications_path

    assert_response :success
    assert_select "[data-testid=alert-bundle]", 1
    assert_select "[data-testid=alert-bundle] .alr-text", text: /and 1 other posted in “Northwind” · 3 new posts/
  end

  test "opening the grouped row marks every alert in it read" do
    sign_in @me
    lead, *rest = @alerts.sort_by(&:created_at).reverse
    get visit_notification_path(lead, also: rest.map(&:id).join(","))

    assert @alerts.all? { |a| a.reload.read? }
  end

  test "the also list can't mark someone else's alerts" do
    stranger = User.create!(username: "bundle_x", email: "bundle_x@example.com", password: "password123", password_confirmation: "password123")
    theirs = Notification.create!(user: stranger, actor: @posters.first, notifiable: @alerts.first.notifiable, notification_type: :community_breath)
    sign_in @me
    get visit_notification_path(@alerts.first, also: theirs.id.to_s)

    assert_not theirs.reload.read?
  end
end
