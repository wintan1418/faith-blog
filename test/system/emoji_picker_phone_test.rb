# frozen_string_literal: true

require "application_system_test_case"

# QA board: the emoji picker opened half off the screen in the Breath
# composer on phones, and stayed open after tapping back into the text box
# (Breath, reply and inbox composers alike).
class EmojiPickerPhoneTest < ApplicationSystemTestCase
  include Warden::Test::Helpers

  driven_by :selenium, using: :headless_chrome, screen_size: [ 390, 844 ], options: { name: :emoji_phone } do |o|
    o.add_emulation(device_metrics: { width: 390, height: 844, pixelRatio: 2, touch: true })
  end

  setup do
    @me = create_member("emoji_me", welcomed_at: Time.current, tour_completed_at: Time.current, onboarding_dismissed_at: Time.current)
    login_as @me, scope: :user
  end

  teardown { Warden.test_reset! }

  # login_as signs in on the browser's next request; a stray request left over
  # from the previous test (a poll, a stream) can take it first and leave this
  # one signed out. Sign in again if the page asked for it.
  def visit_signed_in(path)
    visit path
    return unless page.has_current_path?(new_user_session_path, wait: 0)

    login_as @me, scope: :user
    visit path
  end

  def picker_rect(scope)
    page.evaluate_script("(() => { const r = document.querySelector('#{scope} [data-emoji-picker-target=\"picker\"]').getBoundingClientRect(); return [r.left, r.right, r.top, r.bottom, window.innerWidth] })()")
  end

  def tap(selector)
    page.execute_script("(() => { const el = document.querySelector(\"#{selector}\"); el.dispatchEvent(new PointerEvent('pointerdown', { bubbles: true, pointerType: 'touch' })); el.click() })()")
  end

  test "Breath composer: the picker is fully on screen, and tapping the text box closes it" do
    visit_signed_in feed_path
    first("[data-action='click->composer-modal#open']", visible: :all).execute_script("this.click()")
    scope = ".eg-cmp-scope"
    find("#{scope} [data-emoji-picker-target='button']").click
    assert_selector "#{scope} [data-emoji-picker-target='picker']:not(.hidden)", visible: :all
    left, right, _top, _bottom, width = picker_rect(scope)
    assert_operator left, :>=, 0, "picker starts off the left edge (#{left})"
    assert_operator right, :<=, width, "picker runs off the right edge (#{right} > #{width})"

    tap("#{scope} trix-editor")
    assert_selector "#{scope} [data-emoji-picker-target='picker'].hidden", visible: :all
  end

  test "Inbox composer: tapping the message box closes the picker" do
    chat = Conversation.find_or_create_between!(@me, create_member("emoji_friend"))
    visit_signed_in conversation_path(chat)
    scope = ".msg-compose"
    find("#{scope} [data-emoji-picker-target='button']").click
    assert_selector "#{scope} [data-emoji-picker-target='picker']:not(.hidden)", visible: :all
    tap("#{scope} textarea")
    assert_selector "#{scope} [data-emoji-picker-target='picker'].hidden", visible: :all
  end
end
