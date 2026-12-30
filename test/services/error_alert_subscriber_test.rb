# frozen_string_literal: true

require "test_helper"

class ErrorAlertSubscriberTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  class BrokenJob < ApplicationJob
    def perform = raise(NoMethodError, "undefined method for nil")
  end

  setup do
    @store = Rails.cache
    Rails.cache = ActiveSupport::Cache::MemoryStore.new
    @subscriber = ErrorAlert::Subscriber.new
  end

  teardown { Rails.cache = @store }

  def boom(klass = RuntimeError, message = "boom")
    raise klass, message
  rescue klass => e
    e
  end

  test "an unhandled error raises an alert" do
    assert_enqueued_with(job: ErrorAlertJob) do
      @subscriber.report(boom, handled: false, severity: :error, context: {}, source: "application.active_support")
    end
  end

  test "a job that fails tells the admins which job" do
    job = BrokenJob.new
    @subscriber.report(boom(NoMethodError), handled: false, severity: :error, context: { job: job }, source: "job.perform")
    title, detail, = enqueued_jobs.find { |j| j["job_class"] == "ErrorAlertJob" }["arguments"]
    assert_match "BrokenJob failed (NoMethodError)", title
    assert_match "Job: #{BrokenJob.name}", detail
  end

  test "a real job failure reaches the subscriber through Rails.error" do
    Rails.error.subscribe(@subscriber)
    assert_enqueued_with(job: ErrorAlertJob) do
      assert_raises(NoMethodError) { Rails.error.record { BrokenJob.perform_now } }
    end
  ensure
    Rails.error.unsubscribe(@subscriber)
  end

  test "warnings, page crashes, 404s and the alert job itself don't alert" do
    assert_no_enqueued_jobs only: ErrorAlertJob do
      @subscriber.report(boom, handled: true, severity: :warning, context: {})
      @subscriber.report(boom, handled: false, severity: :error, context: { controller: Object.new })
      @subscriber.report(boom(ActiveRecord::RecordNotFound), handled: false, severity: :error, context: {})
      @subscriber.report(boom, handled: false, severity: :error, context: { job: ErrorAlertJob.new })
    end
  end

  test "handled errors reported as :error do alert" do
    assert_enqueued_jobs 1, only: ErrorAlertJob do
      @subscriber.report(boom, handled: true, severity: :error, context: {})
    end
  end

  test "the same error repeats into one alert, and a storm of different ones stops at the limit" do
    assert_enqueued_jobs 1, only: ErrorAlertJob do
      5.times { @subscriber.report(boom, handled: false, severity: :error, context: {}) }
    end
    clear_enqueued_jobs
    Rails.cache.clear
    errors = (1..30).map { |i| Class.new(StandardError) { define_singleton_method(:name) { "StormError#{i}" } } }
    errors.each { |klass| @subscriber.report(klass.new("x"), handled: false, severity: :error, context: {}) }
    assert_equal ErrorAlert::Subscriber::STORM_LIMIT, enqueued_jobs.count { |j| j["job_class"] == "ErrorAlertJob" }
  end
end
