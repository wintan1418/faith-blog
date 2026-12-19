# frozen_string_literal: true

require "test_helper"
require "minitest/mock"

class GivingTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers
  include ActionMailer::TestHelper

  setup do
    seen = { tour_completed_at: Time.current, welcomed_at: Time.current }
    @member = create_member("give_member", **seen)
    @admin = create_member("give_admin", **seen)
    @admin.update_columns(role: User.roles[:admin])
    @env = ENV.to_h.slice("DONATIONS_PUBLIC", "PAYSTACK_SECRET_KEY")
    ENV.delete("DONATIONS_PUBLIC")
    ENV.delete("PAYSTACK_SECRET_KEY")
  end

  teardown do
    %w[DONATIONS_PUBLIC PAYSTACK_SECRET_KEY].each { |k| @env.key?(k) ? ENV[k] = @env[k] : ENV.delete(k) }
  end

  test "hidden from visitors and members when switched off" do
    ENV["DONATIONS_PUBLIC"] = "0"
    get give_path
    assert_response :not_found
    sign_in @member
    get give_path
    assert_response :not_found
  end

  test "admins see the preview with giving switched off" do
    ENV["DONATIONS_PUBLIC"] = "0"
    sign_in @admin
    get give_path
    assert_response :success
    assert_match "only admins can see this page", response.body
  end

  test "open to everyone by default: bank transfer, what we're raising for, and who to contact" do
    get give_path
    assert_response :success
    assert_no_match "only admins can see", response.body
    assert_select "button.give-submit", count: 0 # no Paystack key: no card form
    assert_select ".gv-tab", count: 6
    assert_equal %w[venmo cashapp usd eur gbp ngn], css_select(".gv-tab").map { |tab| tab["data-account"] }
    assert_select ".gv-account h3", text: /Cash App \(United States\)/
    assert_select "a.gv-link-btn.is-cashapp[href=?]", "https://cash.app/$EmmanuelBoateng33"
    assert_select ".gv-account h3", text: /Nigeria \(Naira\)/
    assert_select ".gv-account h3", text: /United States \(US dollars\)/
    assert_select ".gv-account h3", text: /United Kingdom \(British pounds\)/
    assert_select ".gv-account h3", text: /Europe \(Euros\)/
    assert_select ".gv-account h3", text: /Venmo \(United States\)/
    assert_select "[data-testid=give-link-venmo][href^='https://venmo.com/'][target=_blank]", text: "Open Venmo"
    %w[0241384038 214576492569 101019644 04-13-07 GB82CLJU04130735348916 CLJUGB21XXX].each do |value|
      assert_select ".gv-field[data-copy-text-text-value=?] .gv-value", value, text: value
    end
    assert_select ".gv-copy-all", count: 6
    assert_match "bank accounts are the founder's own", response.body
    assert_select ".gv-goal-amount", text: "$30,000"
    assert_select ".gv-goal-label", text: /Audio Bible, Reels, and Multilingual/
    assert_select ".gv-stage", count: 3
    assert_select ".gv-stage.is-next .gv-next-item", count: 3
    assert_select ".gv-stage.is-next", text: /\$5,150|\$7,000|\$15,350/, count: 0 # one total, not split
    assert_select ".gv-vision h3", text: /\$350,000 over 18 months/
    assert_select ".gv-bar span", count: 5
    assert_select ".gv-contacts a[href=?]", user_path("wintan")
    assert_select ".gv-contacts [data-copy-text-text-value=?]", "wintan1418@gmail.com"
  end

  test "everyone can see it once public" do
    ENV["DONATIONS_PUBLIC"] = "1"
    get give_path
    assert_response :success
    assert_no_match "only admins can see", response.body
  end

  test "without a Paystack key nothing is charged" do
    sign_in @admin
    assert_no_difference -> { Donation.count } do
      post give_path, params: { donation: { amount: 5000, currency: "NGN", frequency: "one_time", email: "a@b.co" } }
    end
    assert_redirected_to give_path
  end

  test "with a key it sends the giver to Paystack checkout" do
    ENV["PAYSTACK_SECRET_KEY"] = "sk_test_x"
    sign_in @admin
    Paystack.stub(:request, { "authorization_url" => "https://checkout.paystack.com/abc" }) do
      post give_path, params: { donation: { amount: 5000, currency: "NGN", frequency: "one_time", email: "a@b.co" } }
    end
    assert_redirected_to "https://checkout.paystack.com/abc"
    d = Donation.last
    assert_equal [ 500_000, "NGN", "pending", @admin.id ], [ d.amount_minor, d.currency, d.status, d.user_id ]
  end

  test "amounts under the minimum are refused" do
    ENV["PAYSTACK_SECRET_KEY"] = "sk_test_x"
    sign_in @admin
    post give_path, params: { donation: { amount: 100, currency: "NGN", frequency: "one_time", email: "a@b.co" } }
    assert_response :unprocessable_entity
    assert_match "at least ₦500", response.body
  end

  test "coming back from Paystack confirms the gift" do
    ENV["PAYSTACK_SECRET_KEY"] = "sk_test_x"
    d = Donation.create!(amount: 5000, currency: "NGN", email: "a@b.co", name: "Grace Ade")
    Paystack.stub(:request, { "status" => "success", "amount" => 500_000, "currency" => "NGN" }) do
      get give_thanks_path(reference: d.reference)
    end
    assert_response :success
    assert_match "Thank you, Grace", response.body
    assert d.reload.paid?
  end

  test "the webhook needs Paystack's signature and marks the gift paid once" do
    ENV["PAYSTACK_SECRET_KEY"] = "sk_test_x"
    d = Donation.create!(amount: 10, currency: "USD", email: "a@b.co")
    body = { event: "charge.success", data: { reference: d.reference, amount: 1000, currency: "USD" } }.to_json

    post give_webhook_path, params: body, headers: { "CONTENT_TYPE" => "application/json", "x-paystack-signature" => "bad" }
    assert_response :unauthorized
    assert_not d.reload.paid?

    sig = OpenSSL::HMAC.hexdigest("SHA512", "sk_test_x", body)
    2.times { post give_webhook_path, params: body, headers: { "CONTENT_TYPE" => "application/json", "x-paystack-signature" => sig } }
    assert_response :ok
    assert d.reload.paid?
  end

  test "the webhook ignores a payment smaller than the gift" do
    ENV["PAYSTACK_SECRET_KEY"] = "sk_test_x"
    d = Donation.create!(amount: 10, currency: "USD", email: "a@b.co")
    body = { event: "charge.success", data: { reference: d.reference, amount: 100, currency: "USD" } }.to_json
    sig = OpenSSL::HMAC.hexdigest("SHA512", "sk_test_x", body)
    post give_webhook_path, params: body, headers: { "CONTENT_TYPE" => "application/json", "x-paystack-signature" => sig }
    assert_not d.reload.paid?
  end

  test "a confirmed gift sends one thank-you email with a receipt" do
    d = Donation.create!(amount: 5000, currency: "NGN", email: "grace@example.com", name: "Grace Ade")
    assert_enqueued_emails 1 do
      d.mark_paid!
      d.mark_paid!
    end
    mail = DonationMailer.thank_you(d.reload)
    assert_equal [ "grace@example.com" ], mail.to
    assert_match "Dear Grace", mail.text_part.body.to_s
    assert_match "₦5,000", mail.text_part.body.to_s
    assert_match d.reference, mail.text_part.body.to_s
  end

  test "the page says gifts pay the volunteers and promises an update" do
    sign_in @admin
    get give_path
    assert_match "serve as volunteers today", response.body
    assert_match "hear back from us", response.body
  end

  test "what visitors copy or tap is counted (the label, never the value)" do
    browser = { "User-Agent" => "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 Chrome/130 Safari/537.36" }
    post give_track_path, params: { event: "copy", label: "usd: Account number" }, headers: browser
    assert_response :no_content
    event = Ahoy::Event.where(name: "Give: copy").last
    assert_equal "usd: Account number", event&.properties&.dig("label")

    post give_track_path, params: { event: "anything_else", label: "x" }
    assert_response :no_content
    assert_equal 0, Ahoy::Event.where(name: "Give: anything_else").count
  end
end
