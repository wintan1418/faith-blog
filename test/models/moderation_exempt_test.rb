# frozen_string_literal: true

require "test_helper"

# The founder's account (super admin) skips the word filter and AI checks;
# everyone else is still checked.
class ModerationExemptTest < ActiveSupport::TestCase
  test "only super admins are exempt" do
    assert create_member("exempt_boss", role: :super_admin).moderation_exempt?
    assert_not create_member("exempt_admin", role: :admin).moderation_exempt?
    assert_not create_member("exempt_member").moderation_exempt?
  end
end
