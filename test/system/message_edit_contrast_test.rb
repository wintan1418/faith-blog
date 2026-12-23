# frozen_string_literal: true

require "application_system_test_case"

# Editing your own message: the text you're editing must be readable in the
# light and dark themes (it used to be white on white, and dark on dark).
class MessageEditContrastTest < ApplicationSystemTestCase
  include Warden::Test::Helpers

  setup do
    @me = create_member("edit_me", welcomed_at: Time.current, tour_completed_at: Time.current, onboarding_dismissed_at: Time.current)
    friend = create_member("edit_friend")
    @chat = Conversation.find_or_create_between!(@me, friend)
    @msg = @chat.messages.create!(sender: @me, body: "I will definitely do it this week", quiet: true)
    login_as @me, scope: :user
  end

  teardown { Warden.test_reset! }

  def luminance(rgb)
    r, g, b = rgb.scan(/\d+/).first(3).map { |v| v.to_i / 255.0 }.map { |c| c <= 0.03928 ? c / 12.92 : ((c + 0.055) / 1.055)**2.4 }
    0.2126 * r + 0.7152 * g + 0.0722 * b
  end

  def contrast(a, b)
    hi, lo = [ luminance(a), luminance(b) ].minmax.reverse
    (hi + 0.05) / (lo + 0.05)
  end

  test "the text being edited is readable in light and dark" do
    [ false, true ].each do |dark|
      visit conversation_path(@chat)
      page.execute_script("for (const el of [document.documentElement, document.body]) { el.classList.toggle('theme-dark', #{dark}); el.classList.toggle('theme-light', #{!dark}) }")
      page.execute_script("document.querySelector('#message_#{@msg.id} [data-action=\"click->message-edit#start\"]').click()")
      input = find(".message-edit-input")
      assert_equal "I will definitely do it this week", input.value
      color, bg = page.evaluate_script("(() => { const s = getComputedStyle(document.querySelector('.message-edit-input')); return [s.color, s.backgroundColor] })()")
      assert_operator contrast(color, bg), :>=, 7, "#{dark ? 'dark' : 'light'}: #{color} on #{bg}"
      cancel_color, cancel_bg = page.evaluate_script("(() => { const b = document.querySelector('.message-edit-cancel'); const s = getComputedStyle(b); const bs = getComputedStyle(b.closest('.msg-bubble')); const bg = bs.backgroundColor; return [s.color, (/rgba\\([^)]*,\\s*0\\)$/.test(bg) && (bs.backgroundImage.match(/rgba?\\([^)]*\\)/) || [])[0]) || bg] })()") # own bubbles are a gradient (inbox_signature.css)
      assert_operator contrast(cancel_color, cancel_bg), :>=, 3, "Cancel in #{dark ? 'dark' : 'light'}: #{cancel_color} on #{cancel_bg}"
    end
  end
end
