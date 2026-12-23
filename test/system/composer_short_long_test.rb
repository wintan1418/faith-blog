# frozen_string_literal: true

require "application_system_test_case"

# Short breath / Long breath in the composer, and keeping what you typed.
class ComposerShortLongTest < ApplicationSystemTestCase
  include Warden::Test::Helpers

  setup do
    @member = create_member("length_writer", welcomed_at: Time.current, tour_completed_at: Time.current,
                            onboarding_dismissed_at: Time.current, seen_release_id: Announcement.maximum(:id).to_i)
    login_as @member, scope: :user
  end

  teardown { Warden.test_reset! }

  test "a short breath holds back past 500 characters; switching to long posts it with a title" do
    open_composer
    within "dialog.fc-composer-dialog" do
      assert_selector ".eg-cmp-length-opt[aria-checked=true][aria-label='Short breath']"
      assert_no_selector "input[name='post[title]']" # no title on a short breath

      type_in_editor("Grace " * 100)
      assert_selector ".eg-cmp-count", text: /too long for a short breath/
      assert find("button[type=submit][value=published]").disabled?

      find(".eg-cmp-length-opt[aria-label='Long breath']").click
      assert_no_selector ".eg-cmp-count", text: /too long/
      find("input[name='post[title]']").fill_in(with: "On waiting well")
      assert_equal "true", find("input[name='post[long_form]']", visible: :all).value
      find("button[type=submit][value=published]").click
    end
    assert_text "On waiting well"
    post = @member.posts.order(:created_at).last
    assert post.long_form?
    assert_equal "On waiting well", post.title
    visit feed_path
    assert_selector ".eg-post-flag.is-long", text: /Long read · \d+ min/
  end

  test "a short breath posts without a title" do
    open_composer
    within "dialog.fc-composer-dialog" do
      type_in_editor("A quick thank you to everyone who prayed.")
      find("button[type=submit][value=published]").click
    end
    assert_text "A quick thank you to everyone who prayed."
    assert_not @member.posts.order(:created_at).last.long_form?
  end

  test "what you typed comes back if the composer is rebuilt" do
    open_composer
    within("dialog.fc-composer-dialog") { type_in_editor("Words I don't want to lose") }
    visit feed_path # the page (and the composer) rebuilt, as when the app reloads a screen
    open_composer
    assert_equal "Words I don't want to lose", editor_text
  end

  test "the new-breath page has one composer, and typing in it works" do
    visit new_post_path
    assert_no_selector "dialog.fc-composer-dialog", visible: :all
    assert_selector "form.eg-cmp trix-editor", count: 1
    wait_for_editor("form.eg-cmp trix-editor")
    find("form.eg-cmp trix-editor").click
    find("form.eg-cmp trix-editor").send_keys("Typed on the page")
    assert_equal "Typed on the page", page.evaluate_script(%(document.querySelector("form.eg-cmp trix-editor").editor.getDocument().toString().trim()))
  end

  private

  def open_composer
    visit feed_path
    trigger = find("[data-action~='click->composer-modal#open']", match: :first, visible: :all)
    page.execute_script("arguments[0].click()", trigger)
    find("dialog.fc-composer-dialog trix-editor", visible: true)
    wait_for_editor("dialog.fc-composer-dialog trix-editor")
  end

  def wait_for_editor(selector)
    assert page.evaluate_async_script(<<~JS, selector), "editor never loaded"
      const [sel, done] = [arguments[0], arguments[arguments.length - 1]]
      const el = document.querySelector(sel)
      const wait = (n) => el && el.editor ? done(true) : n ? setTimeout(() => wait(n - 1), 100) : done(false)
      wait(50)
    JS
  end

  def type_in_editor(text)
    page.execute_script(<<~JS, text)
      const el = document.querySelector("dialog.fc-composer-dialog trix-editor")
      el.focus(); el.editor.insertString(arguments[0])
    JS
  end

  def editor_text
    page.evaluate_script(%(document.querySelector("dialog.fc-composer-dialog trix-editor").editor.getDocument().toString().trim()))
  end
end
