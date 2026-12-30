# frozen_string_literal: true

require "test_helper"

# ApplicationJob's defaults: transient network / deadlock errors retry with
# growing gaps, deleted records discard the job, and a job's own handler wins.
class ApplicationJobRetriesTest < ActiveJob::TestCase
  class FlakyJob < ApplicationJob
    cattr_accessor :error
    def perform = raise(error)
  end

  class OwnRetryJob < ApplicationJob
    retry_on Net::ReadTimeout, wait: 1.second, attempts: 2
    def perform = raise(Net::ReadTimeout)
  end

  class GoneJob < ApplicationJob
    def perform(_record) = nil
  end

  [ Net::OpenTimeout, Net::ReadTimeout, Errno::ECONNRESET, ActiveRecord::Deadlocked ].each do |error|
    test "#{error} is retried later" do
      FlakyJob.error = error
      assert_enqueued_with(job: FlakyJob) { FlakyJob.perform_now }
      assert enqueued_jobs.last["scheduled_at"].present?, "retried with a wait"
    end
  end

  test "Faraday errors retry when Faraday is loaded" do
    require "faraday"
    FlakyJob.error = Faraday::TimeoutError
    assert_enqueued_with(job: FlakyJob) { FlakyJob.perform_now }
  end

  test "gives up after the last attempt and raises" do
    FlakyJob.error = Net::ReadTimeout
    job = FlakyJob.new
    assert_enqueued_jobs(ApplicationJob::TRANSIENT_ATTEMPTS - 1) do
      (ApplicationJob::TRANSIENT_ATTEMPTS - 1).times { job.perform_now }
    end
    assert_raises(Net::ReadTimeout) { job.perform_now }
  end

  test "other errors are not retried" do
    FlakyJob.error = ArgumentError
    assert_no_enqueued_jobs { assert_raises(ArgumentError) { FlakyJob.perform_now } }
  end

  test "a job's own retry_on wins over the default (no double retries)" do
    job = OwnRetryJob.new
    assert_enqueued_jobs(1) { job.perform_now }
    assert_raises(Net::ReadTimeout) { job.perform_now } # its own 2 attempts, not the default 5
  end

  test "a deleted record discards the job" do
    user = create_member("retry_gone")
    GoneJob.perform_later(user)
    serialized = enqueued_jobs.last
    user.destroy!
    assert_nothing_raised { ActiveJob::Base.execute(serialized.merge("executions" => 0)) }
  end
end
