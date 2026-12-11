# frozen_string_literal: true

require "test_helper"

class PhonePolishTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  def make_user(name)
    pass = SecureRandom.base58(16)
    User.create!(username: name, email: "#{name}@example.com", password: pass, password_confirmation: pass)
  end

  test "new brethren show as one card, not one per person, and only to the founder" do
    founder = make_user("founder_polish")
    founder.update!(role: :super_admin)
    founder.mark_email_verified! # so the verify-email banner doesn't take the feed's one notice
    viewer = make_user("viewer_polish")
    viewer.mark_email_verified!
    %w[ruth_polish naomi_polish boaz_polish].each { |name| make_user(name) }

    sign_in founder
    get feed_path
    assert_select ".fc-join-card", count: 1
    assert_select ".fc-join-card", text: /just joined us/

    sign_out founder
    sign_in viewer
    get feed_path
    assert_select ".fc-join-card", count: 0
  end

  test "one banner at a time: an app update comes before verifying the email, and the feed's own notices wait" do
    member = make_user("banner_polish") # email not verified
    sign_in member

    get feed_path
    assert_select ".sec-verify-banner", count: 1
    assert_select ".fc-app-update", count: 0
    assert_no_match(/Take a tour of Brethreign Tomorrow/, response.body)
  end

  test "phones can type a search straight from the feed" do
    member = make_user("search_polish")
    sign_in member

    get feed_path
    assert_select "form.fcat-searchbox[action=?][data-controller=search-suggest]", search_path do
      assert_select "input[type=search][name=q][placeholder=?]", "Search Brethreign"
    end
  end

  test "the posts list address goes to the feed" do
    sign_in make_user("list_polish")
    get "/posts"
    assert_redirected_to feed_path
  end
end
