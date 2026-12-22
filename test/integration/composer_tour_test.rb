# frozen_string_literal: true

require "test_helper"

# After the composer redesign, members who knew the old one get a short
# walkthrough of where things moved, once. Newer members don't.
class ComposerTourTest < ActionDispatch::IntegrationTest
  setup { ENV["AI_MODERATION_STUB"] = "1" }
  teardown { ENV.delete("AI_MODERATION_STUB") }

  def member(name, joined:)
    create_member(name).tap { |user| user.update_columns(created_at: joined) }
  end

  test "an existing member gets the walkthrough in the composer until it's seen" do
    user = member("ct_old", joined: 2.months.ago)
    sign_in user
    get new_post_path
    assert_select "form.fc-composer-form [data-controller=composer-tour][data-composer-tour-key-value=?]",
                  ComposerTourHelper::COMPOSER_TOUR_KEY do
      assert_select "template i", 5
      assert_select "template i[data-tray=write][data-title='Writing help']"
      assert_select "template i[data-tray=more][data-title='More options']"
    end

    user.dismiss_card!(ComposerTourHelper::COMPOSER_TOUR_KEY)
    get new_post_path
    assert_select "[data-controller=composer-tour]", 0
  end

  test "the pop-up composer carries it too" do
    sign_in member("ct_popup", joined: 2.months.ago)
    get feed_path
    assert_select "dialog.fc-composer-dialog [data-controller=composer-tour]", 1
  end

  test "a member who joined after the redesign doesn't get it" do
    sign_in member("ct_new", joined: 1.hour.from_now)
    get new_post_path
    assert_select "[data-controller=composer-tour]", 0
  end

  test "editing a breath doesn't show it" do
    user = member("ct_edit", joined: 2.months.ago)
    post = user.posts.create!(content: "An old breath", status: :published, moderation_status: :approved)
    sign_in user
    get edit_post_path(post)
    assert_select "[data-controller=composer-tour]", 0
  end
end
