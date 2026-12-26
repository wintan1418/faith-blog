# frozen_string_literal: true

require "test_helper"

# "Share to Brethreign": the phone apps open /share with what another app
# shared; the breath and status composers take it from there.
class ShareInboxTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    pass = SecureRandom.base58(16)
    @ada = User.create!(username: "ada_share", email: "ada-share@example.com", password: pass, password_confirmation: pass)
  end

  test "signed out, /share asks you to sign in first" do
    get share_inbox_path
    assert_redirected_to new_user_session_path
  end

  test "the share page offers a breath or your status, with the limits it needs" do
    sign_in @ada
    get share_inbox_path

    assert_response :success
    assert_select "[data-controller=share-inbox][data-share-inbox-max-photos-value='#{Post::MAX_IMAGES}']"
    assert_select "[data-share-inbox-caption-max-value='#{Status::CAPTION_MAX}'][data-share-inbox-text-max-value='#{Status::TEXT_MAX}']"
    assert_select "a[data-testid=share-to-breath]", text: /Post as a breath/
    assert_select "a[data-testid=share-to-status]", text: /Add to your status/
    assert_select "[data-share-inbox-target=empty][hidden]", text: /Nothing to share yet/
  end

  test "a breath from a share takes the photos and keeps the words' line breaks" do
    sign_in @ada
    get new_post_path(from_share: 1, prefill: "Abbie Okafor\nBrand designer <b>hi</b>")

    assert_response :success
    assert_select "[data-controller=share-fill][data-share-fill-max-value='#{Post::MAX_IMAGES}']" do
      assert_select "input[type=file][name='post[images][]']"
    end
    content = css_select("input[name='post[content]']").first&.[]("value").to_s
    assert_includes content, "Abbie Okafor<br>Brand designer &lt;b&gt;hi&lt;/b&gt;"
  end

  test "a plain new breath has no share filling" do
    sign_in @ada
    get new_post_path(prefill: "Hello")
    assert_select "[data-controller=share-fill]", count: 0
  end

  test "a photo status from a share takes one photo and the words as its caption" do
    sign_in @ada
    get new_status_path(kind: "photo", from_share: 1, prefill: "Abbie Okafor, Brand designer")

    assert_response :success
    assert_select ".stc[data-controller~=share-fill][data-share-fill-max-value='1'][data-share-fill-input-value*='status[image]']"
    assert_select "textarea[name='status[body]']", text: "Abbie Okafor, Brand designer"
  end

  test "words alone become a text status, cut to the status limit" do
    sign_in @ada
    get new_status_path(prefill: "x" * (Status::TEXT_MAX + 50))

    assert_select ".stc[data-controller~=share-fill]", count: 0
    assert_select "textarea[name='status[body]']" do |areas|
      assert_equal Status::TEXT_MAX, areas.first.text.strip.length
    end
  end
end
