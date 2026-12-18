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
end
