# frozen_string_literal: true

require "test_helper"

class NotificationsPruneJobTest < ActiveJob::TestCase
  setup do
    @user = create_member("prune_me")
    @actor = create_member("prune_actor")
  end

  def note(age:, read:)
    at = age.ago
    Notification.insert!({ user_id: @user.id, actor_id: @actor.id, notifiable_type: "User", notifiable_id: @actor.id,
                           notification_type: Notification.notification_types[:new_follower],
                           created_at: at, updated_at: at, read_at: (at if read) }, returning: :id).first["id"]
  end

  test "removes old read and very old unread notifications only" do
    old_read = note(age: 91.days, read: true)
    recent_read = note(age: 89.days, read: true)
    old_unread = note(age: 200.days, read: false)
    ancient_unread = note(age: 366.days, read: false)

    NotificationsPruneJob.perform_now

    assert_not Notification.exists?(old_read)
    assert_not Notification.exists?(ancient_unread)
    assert Notification.exists?(recent_read)
    assert Notification.exists?(old_unread)
  end

  test "works across several batches" do
    4.times { note(age: 100.days, read: true) }
    stub_const(NotificationsPruneJob, :BATCH_SIZE, 3) { NotificationsPruneJob.perform_now }
    assert_equal 0, Notification.where(user: @user).count
  end

  test "runs nightly in production" do
    config = ActiveSupport::ConfigurationFile.parse(Rails.root.join("config/recurring.yml"))
    assert_equal "NotificationsPruneJob", config.dig("production", "notifications_prune", "class")
  end

  private

  def stub_const(klass, name, value)
    old = klass.const_get(name)
    klass.send(:remove_const, name)
    klass.const_set(name, value)
    yield
  ensure
    klass.send(:remove_const, name)
    klass.const_set(name, old)
  end
end
