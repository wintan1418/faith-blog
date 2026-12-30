# frozen_string_literal: true

require "test_helper"

# A profile save that fails says so where the member is looking, keeps a good
# photo, and "Show me" without a city no longer throws away everything else.
class SettingsProfileSaveTest < ActionDispatch::IntegrationTest
  setup do
    @member = create_member("sps_member")
    @member.profile.update!(birth_year: Date.current.year - 30)
    sign_in @member
  end

  test "a failed save shows the banner to bring into view and the reason under the field" do
    patch settings_profile_path, params: { profile: { bio: "a" * 501 } }

    assert_response :unprocessable_entity
    assert_select "#profile_errors.pse-banner[role=alert][tabindex='-1'][data-controller=attention]" do
      assert_select ".pse-banner-title", text: "Your changes weren't saved"
      assert_select "li", text: /Bio is too long/
    end
    assert_select "div:has(textarea[name='profile[bio]']) > p.pse-field-error", text: /Bio is too long/
  end

  test "a valid photo is saved and moderated even when another field fails" do
    moderated = []
    AvatarModerationJob.stub(:perform_now, ->(profile) { moderated << profile.id }) do
      AvatarModerationJob.stub(:perform_later, ->(profile) { moderated << profile.id }) do
        patch settings_profile_path, params: { profile: { bio: "a" * 501, avatar: fixture_file_upload("status-photo.jpg", "image/jpeg") } }
      end
    end

    assert_response :unprocessable_entity
    assert_select ".pse-banner-title", text: "Your new photo is saved, but the rest wasn't"
    assert_select "textarea[name='profile[bio]']", text: "a" * 501
    profile = @member.profile.reload
    assert profile.avatar.attached?
    assert_equal "status-photo.jpg", profile.avatar.filename.to_s
    assert_nil profile.bio
    assert_equal [ profile.id ], moderated
    assert_select "img.avs-current[src*='status-photo']"
  end

  test "Show me without a city saves everything else and explains by the switch" do
    patch settings_profile_path, params: { profile: {
      bio: "Hello from the coast", location: "Somewhere unknown", city_id: "", show_in_nearby: "1",
      birth_month: "4", birth_day: "12", avatar: fixture_file_upload("status-photo.jpg", "image/jpeg")
    } }

    assert_redirected_to edit_settings_profile_path
    profile = @member.profile.reload
    assert_equal "Hello from the coast", profile.bio
    assert_equal [ 4, 12 ], [ profile.birth_month, profile.birth_day ]
    assert profile.avatar.attached?
    refute profile.show_in_nearby?

    follow_redirect!
    assert_select "#profile_nearby_note.pse-field-note[role=alert][data-controller=attention]", text: Profile::NEARBY_NEEDS_CITY
    assert_select "input#profile_show_in_nearby[aria-describedby=profile_nearby_note]:not([checked])"

    get edit_settings_profile_path
    assert_select "#profile_nearby_note", count: 0
  end

  test "Show me with a typed city the list knows turns on" do
    patch settings_profile_path, params: { profile: { location: "akure, nigeria", city_id: "", show_in_nearby: "1" } }

    assert_redirected_to user_path(@member.username)
    profile = @member.profile.reload
    assert_equal cities(:akure), profile.city
    assert profile.show_in_nearby?
  end
end
