# frozen_string_literal: true

require "test_helper"

# A new member's first feed asks what they are interested in, once.
class InterestsAtSignupTest < ActionDispatch::IntegrationTest
  setup do
    ENV["AI_MODERATION_STUB"] = "1"
    pw = "Pw-#{SecureRandom.hex(8)}"
    @new_member = User.create!(username: "int_new", email: "int_new@example.com", password: pw)
    @old_member = User.create!(username: "int_old", email: "int_old@example.com", password: pw)
    @old_member.update_column(:created_at, Time.utc(2026, 11, 1))
  end

  test "a new member's first feed opens the picker with a welcome, and only once" do
    sign_in @new_member
    get feed_path
    assert_select ".fcat[data-feed-picker-auto-value=true]"
    assert_select "#fcat-title", /What are you interested in/
    get feed_path
    assert_select ".fcat[data-feed-picker-auto-value=false]"
    assert_select "#fcat-title", "Make your feed yours"
  end

  test "what they pick is saved as their feed" do
    sign_in @new_member
    get feed_path
    patch settings_feed_path, params: { mode: "mix", categories: %w[people faith] }
    assert_equal %w[people faith], @new_member.reload.feed_mix
  end

  test "members from before are not asked" do
    sign_in @old_member
    get feed_path
    assert_select ".fcat[data-feed-picker-auto-value=false]"
  end
end
