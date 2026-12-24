# frozen_string_literal: true

require "test_helper"

class AvatarShapesAndFollowMorphTest < ActionDispatch::IntegrationTest
  setup do
    @member = create_user("shapeduser")
    @other = create_user("otherperson")
  end

  test "a member picks a photo frame and it shows on their profile and in lists" do
    sign_in @member
    patch settings_profile_path, params: { profile: { avatar_shape: "pebble" } }

    assert_equal "pebble", @member.profile.reload.avatar_shape

    get user_path(@member.username)
    assert_select ".profile-avatar-wrap.ava-shape.ava-shape-pebble"

    sign_in @other
    get people_path
    assert_select ".fc-people-avatar.ava-shape-pebble"
  end

  test "settings shows every frame with the chosen one checked" do
    @member.profile.update!(avatar_shape: "leaf")
    sign_in @member
    get edit_settings_profile_path

    assert_select ".avs-option input[type=radio]", Profile::AVATAR_SHAPES.size
    assert_select ".avs-option input[value=leaf][checked]"
  end

  test "an unknown frame is refused and a circle adds no class" do
    assert_not @member.profile.update(avatar_shape: "star")
    assert_equal "circle", Profile.new.avatar_shape_key

    sign_in @other
    get user_path(@member.username)
    assert_select ".profile-avatar-wrap.ava-shape", 0
  end

  test "the follow reply's button springs in" do
    sign_in @member
    get user_path(@other.username)
    assert_select "[data-follow-actions='#{@other.id}'][data-controller='follow-morph'] button.fmo-btn", minimum: 1
    assert_select "button.fmo-arrive", 0

    post follow_user_path(@other.username), as: :turbo_stream
    assert_includes response.body, "fmo-btn fmo-btn--on fmo-arrive"

    delete unfollow_user_path(@other.username), as: :turbo_stream
    assert_match(/fmo-btn fmo-arrive/, response.body)
  end

  private

  def create_user(username)
    User.create!(username: username, email: "#{username}@example.com",
                 password: "password123", password_confirmation: "password123")
  end
end
