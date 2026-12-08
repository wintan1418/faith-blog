require "test_helper"

# EMAIL_MODE=security sends only the emails that keep accounts working and
# safe; everything else stays in the app. EMAIL_MODE=all sends everything.
class EmailModeTest < ActionMailer::TestCase
  setup do
    @user = create_member("mailmode_member")
    @original = ENV["EMAIL_MODE"]
  end

  teardown { ENV["EMAIL_MODE"] = @original }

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

  test "security mode holds welcome emails" do
    ENV["EMAIL_MODE"] = "security"
    assert_no_emails do
      WelcomeMailer.with(user: @user).welcome.deliver_now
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
