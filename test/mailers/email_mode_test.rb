require "test_helper"

# EMAIL_MODE=security sends only the emails that keep accounts working and
# safe; everything else stays in the app. EMAIL_MODE=all sends everything.
class EmailModeTest < ActionMailer::TestCase
  setup do
    @user = create_member("mailmode_member")
    @original = ENV["EMAIL_MODE"]
  end

  teardown { ENV["EMAIL_MODE"] = @original }

  private

  def with_engage_allowance(count, &)
    saved = ENV["ENGAGE_EMAILS_PER_DAY"]
    ENV["ENGAGE_EMAILS_PER_DAY"] = count.to_s
    Rails.stub(:cache, ActiveSupport::Cache::MemoryStore.new, &)
  ensure
    ENV["ENGAGE_EMAILS_PER_DAY"] = saved
  end

  public

  test "security mode sends sign-up and sign-in codes" do
    ENV["EMAIL_MODE"] = "security"
    assert_emails 2 do
      AccountSecurityMailer.with(user: @user, code: "123456").verification_code.deliver_now
      AccountSecurityMailer.with(user: @user, code: "654321").sign_in_code.deliver_now
    end
  end

  test "security mode sends password reset" do
    ENV["EMAIL_MODE"] = "security"
    assert_emails 1 do
      Devise::Mailer.reset_password_instructions(@user, "token").deliver_now
    end
  end

  test "security mode sends welcome, digest and we-missed-you emails within a daily allowance" do
    ENV["EMAIL_MODE"] = "security"
    with_engage_allowance(2) do
      assert_emails 2 do
        WelcomeMailer.with(user: @user).welcome.deliver_now
        WeeklyDigestMailer.with(user: @user).weekly_digest.deliver_now
      end
      assert_no_emails { WelcomeMailer.with(user: @user).welcome.deliver_now }
      assert_equal 3, EmailBudget.used_today
    end
  end

  test "security mode still holds the per-reply notification emails" do
    ENV["EMAIL_MODE"] = "security"
    assert_not_includes ApplicationMailer::ENGAGE_MAILERS, "NotificationMailer"
    assert_not_includes ApplicationMailer::ENGAGE_MAILERS, "BroadcastMailer"
  end

  test "an allowance of 0, or a cache that can't count, sends none of them" do
    ENV["EMAIL_MODE"] = "security"
    with_engage_allowance(0) { assert_no_emails { WelcomeMailer.with(user: @user).welcome.deliver_now } }
    assert_no_emails { WelcomeMailer.with(user: @user).welcome.deliver_now } # the test cache is a null store
  end

  test "security alerts never use up the allowance" do
    ENV["EMAIL_MODE"] = "security"
    with_engage_allowance(1) do
      AccountSecurityMailer.with(user: @user, code: "123456").verification_code.deliver_now
      assert_equal 0, EmailBudget.used_today
    end
  end

  test "all mode sends welcome emails again" do
    ENV["EMAIL_MODE"] = "all"
    assert_emails 1 do
      WelcomeMailer.with(user: @user).welcome.deliver_now
    end
  end

  test "only account, team and receipt mailers are essential" do
    ENV["EMAIL_MODE"] = "security"
    assert ApplicationMailer.essential?("AccountSecurityMailer")
    assert ApplicationMailer.essential?("Devise::Mailer")
    assert_not ApplicationMailer.essential?("NotificationMailer")
    assert_not ApplicationMailer.essential?("WeeklyDigestMailer")
    assert_not ApplicationMailer.essential?("BroadcastMailer")
    assert ApplicationMailer.essential?("OutreachMailer"), "founder outreach is sent by hand, one at a time"
  end
end
