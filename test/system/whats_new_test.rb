# frozen_string_literal: true

require "application_system_test_case"

# "What's new" opens once the start screen has gone, and counts as seen when
# someone closes or finishes it, not when the page moves on before anyone
# could read it.
class WhatsNewTest < ApplicationSystemTestCase
  include Warden::Test::Helpers

  setup do
    @release = Announcement.create!(kind: :release, kicker: "What's new", title: "What's new · test",
                                    body: "📱 Now on Google Play — Get the app.\n🙏 Grateful — One thanks a day.")
    @me = create_member("news_reader", welcomed_at: Time.current, tour_completed_at: Time.current, onboarding_dismissed_at: Time.current)
    @me.update_columns(created_at: 3.days.ago)
    login_as @me, scope: :user
  end

  teardown { Warden.test_reset! }

  test "it opens on the feed and closing it marks it seen" do
    visit feed_path
    assert_selector "dialog.wn[open]", text: "Now on Google Play", wait: 8
    sleep 1.6
    find("dialog.wn .wn-close").click
    assert_no_selector "dialog.wn[open]", wait: 4
    assert_equal @release.id, @me.reload.seen_release_id
  end

  test "moving on before it could be read doesn't count it as seen" do
    visit feed_path
    assert_selector "dialog.wn[open]", wait: 8
    page.execute_script("document.querySelector('dialog.wn').close()")
    sleep 0.5
    assert_not_equal @release.id, @me.reload.seen_release_id
  end
end
