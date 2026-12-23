# frozen_string_literal: true

require "test_helper"

class MemberTimeZoneTest < ActiveSupport::TestCase
  test "one-zone countries, and the nearest zone in big ones" do
    assert_equal "Africa/Lagos", MemberTimeZone.nearest_zone("NG", 6.5, 3.4)
    assert_equal "Europe/London", MemberTimeZone.nearest_zone("GB", 51.5, -0.1)
    assert_equal "America/Los_Angeles", MemberTimeZone.nearest_zone("US", 34.05, -118.24)
    assert_equal "America/New_York", MemberTimeZone.nearest_zone("US", 40.7, -74.0)
  end

  test "unknown places fall back to Lagos" do
    assert_equal "Africa/Lagos", MemberTimeZone.nearest_zone("ZZ")
    assert_equal "Africa/Lagos", MemberTimeZone.for(create_member("no_place_pat"))
  end
end
