# frozen_string_literal: true

require "application_system_test_case"

# The composer pop-up is built the first time it opens, not on every page:
# its editor and ~300 elements made every tab change slower on phones.
class ComposerBuiltOnOpenTest < ApplicationSystemTestCase
  include Warden::Test::Helpers

  setup do
    @member = create_member("lazy_composer", welcomed_at: Time.current, seen_release_id: Announcement.maximum(:id).to_i)
    login_as @member, scope: :user
  end

  teardown { Warden.test_reset! }

  def live_editors = page.evaluate_script(%(document.querySelectorAll("dialog.fc-composer-dialog trix-editor").length))

  test "a page carries the composer unbuilt, and opening it builds it ready to type" do
    visit feed_path
    assert_selector "dialog.fc-composer-dialog template", visible: :all
    assert_equal 0, live_editors, "no editor is built until the composer opens"

    find(".eg-composer-input").click
    assert_selector "dialog.fc-composer-dialog[open] trix-editor"
    assert_equal 1, live_editors
    find("dialog.fc-composer-dialog trix-editor").send_keys("Grateful today")
    assert_selector "dialog.fc-composer-dialog trix-editor", text: "Grateful today"

    # Closing and opening again keeps what was typed (it's built once).
    find("dialog.fc-composer-dialog .eg-cmp-close").click
    assert_no_selector "dialog.fc-composer-dialog[open]"
    find(".eg-composer-input").click
    assert_selector "dialog.fc-composer-dialog[open] trix-editor", text: "Grateful today"
    assert_equal 1, live_editors
  end

  test "a shortcut that opens it in a mode with starter text still lands in that mode" do
    visit feed_path
    page.execute_script(<<~JS)
      const b = document.createElement("button")
      b.type = "button"; b.id = "pray-shortcut"; b.textContent = "Pray"
      b.dataset.action = "click->composer-modal#openWith"
      b.dataset.composerModalModeParam = "prayer"
      b.dataset.composerModalPrefillParam = "Please pray with me: "
      document.querySelector(".fc-page").append(b)
    JS
    # Pressed from script: the first-visit tour's shade covers the page here.
    page.execute_script(%(document.getElementById("pray-shortcut").click()))
    within "dialog.fc-composer-dialog[open]" do
      assert_selector "button[role=radio][data-mode=prayer][aria-checked=true]"
      assert_selector "trix-editor", text: "Please pray with me:"
    end
  end
end
