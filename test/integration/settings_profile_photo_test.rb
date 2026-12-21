# frozen_string_literal: true

require "test_helper"

# A refused profile photo shows the reason, not a crash, and keeps the old one.
class SettingsProfilePhotoTest < ActionDispatch::IntegrationTest
  setup do
    @member = create_member("spp_member")
    sign_in @member
  end

  test "a photo that's too big is refused with a message, and the saved one stays" do
    @member.profile.avatar.attach(io: File.open(Rails.root.join("test/fixtures/files/status-photo.jpg")), filename: "old.jpg", content_type: "image/jpeg")
    old = @member.profile.reload.avatar.blob

    stub_const(Profile, :AVATAR_MAX_BYTES, 10) do
      patch settings_profile_path, params: { profile: { bio: "New bio", avatar: fixture_file_upload("status-photo.jpg", "image/jpeg") } }
    end
    assert_response :unprocessable_entity
    assert_match(/too large/, response.body)
    assert_select "textarea", text: "New bio"
    assert_equal old, @member.profile.reload.avatar.blob
  end

  test "the same with no photo saved before" do
    stub_const(Profile, :AVATAR_MAX_BYTES, 10) do
      patch settings_profile_path, params: { profile: { avatar: fixture_file_upload("status-photo.jpg", "image/jpeg") } }
    end
    assert_response :unprocessable_entity
    assert_match(/too large/, response.body)
    assert_not @member.profile.reload.avatar.attached?
  end

  private

  def stub_const(klass, name, value)
    old = klass.const_get(name)
    klass.send(:remove_const, name)
    klass.const_set(name, value)
    yield
  ensure
    klass.send(:remove_const, name)
    klass.const_set(name, old)
  end
end
