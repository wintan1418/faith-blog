# frozen_string_literal: true

require "test_helper"
require "minitest/mock"

class ScriptureLookupTest < ActiveSupport::TestCase
  VERSE = { reference: "John 3:16", text: "For God so loved the world", verses: [], translation: "KJV" }.freeze

  def with_memory_cache
    original = Rails.cache
    Rails.cache = ActiveSupport::Cache::MemoryStore.new
    yield
  ensure
    Rails.cache = original
  end

  def counting_fetch(result)
    calls = 0
    fetcher = ->(_ref) { calls += 1; result }
    ScriptureLookup.stub(:fetch, fetcher) { yield -> { calls } }
  end

  test "a failed lookup is remembered briefly instead of hitting the network on every render" do
    with_memory_cache do
      counting_fetch(nil) do |calls|
        3.times { assert_nil ScriptureLookup.lookup("John 3:16") }
        assert_equal 1, calls.call
      end
      travel ScriptureLookup::MISS_TTL + 1.minute do
        counting_fetch(VERSE) do |calls|
          assert_equal VERSE, ScriptureLookup.lookup("John 3:16")
          assert_equal 1, calls.call
        end
      end
    end
  end

  test "a found verse is cached" do
    with_memory_cache do
      counting_fetch(VERSE) do |calls|
        2.times { assert_equal VERSE, ScriptureLookup.lookup("john 3:16") }
        assert_equal 1, calls.call
      end
    end
  end

  test "a broken cache never breaks the lookup" do
    broken = Object.new
    def broken.read(*) = raise("cache down")
    def broken.write(*, **) = raise("cache down")
    original = Rails.cache
    Rails.cache = broken
    ScriptureLookup.stub(:fetch, VERSE) { assert_equal VERSE, ScriptureLookup.lookup("John 3:16") }
  ensure
    Rails.cache = original
  end

  test "network calls use a short timeout" do
    assert_operator ScriptureLookup::TIMEOUT, :<=, 2
  end
end
