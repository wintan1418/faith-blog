# frozen_string_literal: true

require "test_helper"

# Calm motion is the default; Lively motion is a switch in Settings, Appearance.
class LivelyMotionTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    pass = SecureRandom.base58(16)
    @ada = User.create!(username: "ada_motion", email: "ada-motion@example.com", password: pass, password_confirmation: pass)
  end

  test "calm by default: no lively class, and the switch is in settings, off" do
    sign_in @ada
    get edit_settings_accent_path

    assert_select "html.motion-lively", false
    assert_select "h2", text: "Lively motion"
    assert_select "form[action^=?] .fc-setting-switch[role='switch'][aria-checked='false']", settings_lively_motion_path
  end

  test "switching it on is saved and every page gets the lively class" do
    sign_in @ada
    patch settings_lively_motion_path, params: { on: true }, headers: { "Referer" => edit_settings_accent_url }

    assert_redirected_to edit_settings_accent_url
    assert @ada.reload.lively_motion?
    follow_redirect!
    assert_select "html.motion-lively"
    assert_select ".fc-setting-switch[aria-checked='true']"

    patch settings_lively_motion_path, params: { on: false }
    assert_not @ada.reload.lively_motion?
  end

  test "signed out pages stay calm" do
    get root_path
    assert_select "html.motion-lively", false
  end
end
