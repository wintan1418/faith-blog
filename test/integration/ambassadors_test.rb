# frozen_string_literal: true

require "test_helper"

class AmbassadorsTest < ActionDispatch::IntegrationTest
  setup do
    @admin = create_member("amb_admin", role: :admin)
  end

  def form_params(overrides = {})
    { ambassador_application: { name: "Ama Mensah", email: "ama@example.com", country: "GH", city: "Accra",
                                reach: %w[schools churches], source: "flyer" }.merge(overrides),
      SignupGuard::TOKEN_PARAM => SignupGuard.form_token(issued_at: 1.minute.ago) }
  end

  test "anyone can open the page, and a flyer's country is chosen for them" do
    get ambassadors_path(country: "gh", ref: "flyer")
    assert_response :success
    assert_select "select#ambassador_application_country option[selected][value=GH]"
    assert_select "input[name='ambassador_application[source]'][value=flyer]"
  end

  test "signing up saves the volunteer and thanks them" do
    assert_difference -> { AmbassadorApplication.count }, 1 do
      post ambassadors_path, params: form_params
    end
    assert_redirected_to thanks_ambassadors_path
    a = AmbassadorApplication.last
    assert_equal %w[schools churches], a.reach
    assert_equal "Ghana", a.country_name
  end

  test "a country and at least one place to share are needed" do
    assert_no_difference -> { AmbassadorApplication.count } do
      post ambassadors_path, params: form_params(country: "", reach: [])
    end
    assert_response :unprocessable_entity
  end

  test "bots filling the hidden field are turned away" do
    assert_no_difference -> { AmbassadorApplication.count } do
      post ambassadors_path, params: form_params.merge(SignupGuard::HONEYPOT_PARAM => "spam")
    end
  end

  test "admins see sign-ups by country and can download them" do
    post ambassadors_path, params: form_params
    sign_in @admin
    get admin_ambassador_applications_path
    assert_response :success
    assert_select "td", text: /Ama Mensah/
    assert_select "nav a", text: /Ghana \(1\)/
    get admin_ambassador_applications_path(format: :csv)
    assert_includes response.body, "ama@example.com"
  end

  test "members can't see the admin list" do
    sign_in create_member("amb_member")
    get admin_ambassador_applications_path
    assert_response :redirect
  end

  test "marking a volunteer active gives the Ambassador badge; changing it takes it off" do
    member = create_member("amb_vol")
    post ambassadors_path, params: form_params(email: member.email)
    application = AmbassadorApplication.last
    sign_in @admin
    patch admin_ambassador_application_path(application), params: { status: "active" }
    assert_equal member, application.reload.user
    assert member.user_badges.exists?(slug: "ambassador")
    get user_path(member.username, tab: "about") # milestones live on About
    assert_select ".profile-badge.is-ambassador", text: /Brethreign Ambassador/

    patch admin_ambassador_application_path(application), params: { status: "contacted" }
    assert_not member.user_badges.exists?(slug: "ambassador")
  end

  test "someone who signed up before joining is matched when they join" do
    post ambassadors_path, params: form_params(email: "later@example.com")
    joined = User.create!(username: "amb_later", email: "later@example.com", password: SecureRandom.base58(24))
    assert_equal joined, AmbassadorApplication.last.user
  end
end
