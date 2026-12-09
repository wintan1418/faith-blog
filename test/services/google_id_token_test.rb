# frozen_string_literal: true

require "test_helper"
require "minitest/mock"

# Regression for 9 Dec 2026: one ECONNRESET while fetching Google's keys left
# googleauth with an empty key set it wouldn't refresh for an hour, so every app
# Google sign-in failed until the server restarted.
class GoogleIdTokenTest < ActiveSupport::TestCase
  PAYLOAD = { "sub" => "uid", "email" => "a@example.com", "email_verified" => true }.freeze

  def sequence(*steps)
    calls = 0
    verify = ->(_token, aud:) {
      step = steps[calls] || steps.last
      calls += 1
      raise step if step.is_a?(Class) || step.is_a?(Exception)
      step
    }
    [ verify, -> { calls } ]
  end

  def with_forget_counter
    forgets = 0
    Google::Auth::IDTokens.stub(:forget_sources!, -> { forgets += 1 }) { yield -> { forgets } }
  end

  test "a reset connection is retried with fresh key sources" do
    verify, calls = sequence(Errno::ECONNRESET, PAYLOAD)
    with_forget_counter do |forgets|
      Google::Auth::IDTokens.stub(:verify_oidc, verify) do
        assert_equal PAYLOAD, GoogleIdToken.verify("t", aud: [ "x" ])
      end
      assert_equal 2, calls.call
      assert_equal 1, forgets.call
    end
  end

  test "a stale or empty key set is refreshed once" do
    verify, calls = sequence(Google::Auth::IDTokens::SignatureError.new("Token not verified"), PAYLOAD)
    with_forget_counter do |forgets|
      Google::Auth::IDTokens.stub(:verify_oidc, verify) do
        assert_equal PAYLOAD, GoogleIdToken.verify("t", aud: [ "x" ])
      end
      assert_equal 2, calls.call
      assert_equal 1, forgets.call
    end
  end

  test "a bad signature still fails after one refresh" do
    verify, calls = sequence(Google::Auth::IDTokens::SignatureError.new("bad"))
    with_forget_counter do
      Google::Auth::IDTokens.stub(:verify_oidc, verify) do
        assert_raises(Google::Auth::IDTokens::SignatureError) { GoogleIdToken.verify("t", aud: [ "x" ]) }
      end
    end
    assert_equal 2, calls.call
  end

  test "an expired token fails at once, with no key refresh" do
    verify, calls = sequence(Google::Auth::IDTokens::ExpiredTokenError.new("expired"))
    with_forget_counter do |forgets|
      Google::Auth::IDTokens.stub(:verify_oidc, verify) do
        assert_raises(Google::Auth::IDTokens::ExpiredTokenError) { GoogleIdToken.verify("t", aud: [ "x" ]) }
      end
      assert_equal 1, calls.call
      assert_equal 0, forgets.call
    end
  end

  test "Google unreachable after retries raises Unavailable" do
    verify, calls = sequence(Net::OpenTimeout)
    with_forget_counter do
      Google::Auth::IDTokens.stub(:verify_oidc, verify) do
        assert_raises(GoogleIdToken::Unavailable) { GoogleIdToken.verify("t", aud: [ "x" ]) }
      end
    end
    assert_equal GoogleIdToken::ATTEMPTS, calls.call
  end
end
