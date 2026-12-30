# frozen_string_literal: true

require "test_helper"

# Every job must land on a queue some worker in config/queue.yml polls,
# or it would sit in solid_queue_ready_executions forever.
class JobQueuesTest < ActiveSupport::TestCase
  EXPECTED = {
    "realtime"   => %w[PushNotificationJob MessageModerationJob],
    "moderation" => %w[AiModerationGateJob AiModerationReviewJob AvatarModerationJob PortfolioModerationJob ModerationBacklogSweepJob
                       CommentModerationGateJob],
    "default"    => %w[BadgeCheckJob WelcomeNoteJob ErrorAlertJob AppleTokenRevokeJob ScheduledPostPublisherJob SiteHealthCheckJob
                       IndexNowFlushJob SearchConsoleRefreshJob],
    "fanout"     => %w[WeeklyDigestFanoutJob BroadcastFanoutJob BreathFanoutJob BirthdayNotificationsJob AppUpdateReminderJob
                       BibleReminderJob FeedbackCampaignDeliveryJob SeriesPartAlertJob WaitlistLaunchJob],
    "assistant"  => %w[OfficeReplyJob],
    "ai"         => %w[BotWriterJob BotsRefreshJob DailyPicksJob ScreenScoutJob BibleQuizTopUpJob ChapterPrayerJob ScriptureInsightJob],
    "bulk"       => %w[BibleQuizWarmPoolJob AnalyticsCleanupJob AccountSecurityCleanupJob SearchIndexingNightlyJob
                       NotificationsPruneJob]
  }.freeze

  def polled_queues
    config = ActiveSupport::ConfigurationFile.parse(Rails.root.join("config/queue.yml"))
    config.fetch("production").fetch("workers").flat_map { |w| Array(w["queues"]) }
  end

  test "jobs are on their named queues" do
    EXPECTED.each do |queue, jobs|
      jobs.each { |job| assert_equal queue, job.constantize.new.queue_name, "#{job} should be on #{queue}" }
    end
  end

  test "every job, mailer, push and broadcast queue has a production worker" do
    Rails.application.eager_load!
    queues = polled_queues
    assert_equal queues.uniq, queues, "a queue is polled by two worker blocks"
    refute_includes queues, "*"

    jobs = ApplicationJob.descendants + [ ApplicationPushNotificationJob ]
    jobs.each { |job| assert_includes queues, job.new.queue_name, "#{job} is on an unpolled queue" }

    assert_includes queues, ApplicationPushNotification.queue_name.to_s
    assert_equal "realtime", ApplicationPushNotification.queue_name.to_s
    assert_equal "mailers", ActionMailer::Base.deliver_later_queue_name.to_s
    assert_includes queues, "mailers"
    [ Turbo::Streams::BroadcastJob, Turbo::Streams::BroadcastStreamJob, Turbo::Streams::ActionBroadcastJob ].each do |job|
      assert_equal "realtime", job.new.queue_name
    end
    [ ActiveStorage::AnalyzeJob, ActiveStorage::PurgeJob ].each do |job|
      assert_includes queues, job.new.queue_name
    end
    # Recurring "command:" tasks run as SolidQueue::RecurringJob. Unpolled, the
    # hourly finished-jobs cleanup sat unrun from 19 Nov (254 waiting).
    assert_includes queues, SolidQueue::RecurringJob.new.queue_name
  end

  test "slow AI work and fan-outs each have their own threads" do
    workers = ActiveSupport::ConfigurationFile.parse(Rails.root.join("config/queue.yml")).fetch("production").fetch("workers")
    block = ->(queue) { workers.find { |w| Array(w["queues"]).include?(queue) } }

    assert_not_equal block.("ai"), block.("fanout"), "bots and fan-outs share a worker"
    assert_not_equal block.("ai"), block.("default")
    assert_not_equal block.("assistant"), block.("default"), "Office replies hold up the default queue"
    assert_equal "assistant", Array(block.("ai")["queues"]).first, "a member's Office reply should go before bot work"
    assert_operator block.("ai")["threads"], :>=, 2
    assert_operator block.("fanout")["threads"], :>=, 2
    assert_operator workers.sum { |w| w["threads"].to_i }, :<=, 16, "too many job threads for one server"
  end

  test "recurring tasks use their job's own queue" do
    config = ActiveSupport::ConfigurationFile.parse(Rails.root.join("config/recurring.yml"))
    config.fetch("production").each_value do |task|
      refute task.key?("queue"), "recurring task pins a queue: #{task.inspect}"
    end
  end
end
