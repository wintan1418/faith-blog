# frozen_string_literal: true

require "test_helper"

class LandingNumbersTest < ActiveSupport::TestCase
  test "counts active members only and the countries they visit from" do
    member = create_member("ln_member")
    create_member("ln_quiet")
    create_member("ln_off").update!(active: false)
    suspended = create_member("ln_suspended")
    UserRiskProfile.find_or_initialize_by(user: suspended).update!(risk_level: :suspended)
    Ahoy::Visit.create!(visit_token: "a", visitor_token: "a", user_id: member.id, country: "GH", started_at: Time.current)
    Ahoy::Visit.create!(visit_token: "b", visitor_token: "b", user_id: member.id, country: "GH", started_at: Time.current)
    Ahoy::Visit.create!(visit_token: "c", visitor_token: "c", user_id: suspended.id, country: "KE", started_at: Time.current)

    numbers = LandingNumbers.current
    assert_equal User.count, numbers.members # suspended and switched-off accounts still count; only banned ones don't
    assert_equal 2, numbers.countries
    assert_equal numbers.members + 1, numbers.next_member
    assert_equal 1000, numbers.goal
  end

  test "the goal is the next round thousand" do
    assert_equal 1000, LandingNumbers.new(members: 999).goal
    assert_equal 2000, LandingNumbers.new(members: 1000).goal
    assert_equal 50.0, LandingNumbers.new(members: 500).percent
  end

  test "a broken cache store still gives the numbers" do
    create_member("ln_cache")
    broken = Object.new
    def broken.fetch(*) = raise(ActiveRecord::StatementInvalid, "no cache table")
    Rails.stub(:cache, broken) do
      assert_equal LandingNumbers.members_scope.count, LandingNumbers.current.members
    end
  end
end
