# frozen_string_literal: true

require "test_helper"

# Gifts by Venmo or transfer: a giver says "I've sent it", an admin confirms it
# when it lands, and confirmed gifts show as the phase's progress on /give.
class GivingGiftsTest < ActionDispatch::IntegrationTest
  include ActionMailer::TestHelper

  setup do
    @admin = create_member("gift_admin", role: :admin)
    @member = create_member("gift_member")
  end

  test "a guest can report a gift; it waits for an admin and isn't counted yet" do
    assert_difference -> { GivingGift.reported.count }, 1 do
      post give_sent_path, params: { giving_gift: { amount: "1000", currency: "USD", via: "venmo", name: "Grace Lee", email: "grace@example.com" } }
    end
    assert_redirected_to give_path(anchor: "give-sent")
    follow_redirect!
    assert_select ".gvp-sent[open] .gvp-sent-done", text: /We'll confirm your gift/
    assert_equal 0, GivingGift.progress.raised_usd
  end

  test "a filled hidden field (a bot) saves nothing" do
    assert_no_difference -> { GivingGift.count } do
      post give_sent_path, params: { website: "spam.example", giving_gift: { amount: "5", currency: "USD", via: "venmo" } }
    end
  end

  test "confirming counts it on the page, privately unless the giver chose to show their name" do
    gift = GivingGift.create!(amount: 1000, currency: "USD", via: "venmo", name: "Grace Lee", email: "grace@example.com", status: "reported")
    sign_in @admin
    assert_enqueued_email_with GivingMailer, :thank_you, args: [ gift ] do
      patch admin_giving_gift_path(gift, decision: "confirm"), params: { usd: "1000", received_on: "2026-12-19", send_thanks: "1" }
    end
    assert gift.reload.confirmed?

    get give_path
    assert_select "[data-testid=give-progress-hero] .gv-goal-amount", text: "$1,000"
    assert_select "[data-testid=give-progress] .gvp-total", text: /\$1,000\s+of \$30,000/
    assert_select "[data-testid=give-ledger-row]", 1
    assert_select "[data-testid=give-ledger-row] strong", text: "A giver"
    assert_no_match "Grace", response.body
  end

  test "an admin can record a gift that already arrived, in another currency" do
    sign_in @admin
    post admin_giving_gifts_path, params: { giving_gift: { amount: "200", currency: "GBP", usd: "250", via: "gbp", name: "Tom Hart", show_name: "1", received_on: "2026-12-18" } }

    gift = GivingGift.last
    assert gift.confirmed?
    assert_equal 25_000, gift.usd_cents
    get give_path
    assert_select "[data-testid=give-ledger-row] strong", text: "Tom"
    assert_select "[data-testid=give-ledger-row]", text: /£200.*about \$250/m
  end

  test "confirming without a dollar value is refused for other currencies" do
    gift = GivingGift.create!(amount: 50_000, currency: "NGN", via: "ngn", status: "reported")
    sign_in @admin
    patch admin_giving_gift_path(gift, decision: "confirm"), params: { usd: "" }

    assert_not gift.reload.confirmed?
  end

  test "only admins see the giving admin" do
    sign_in @member
    get admin_giving_gifts_path
    assert_response :redirect

    sign_in @admin
    get admin_giving_gifts_path
    assert_response :success
    assert_select "[data-testid=giving-admin-total]"
  end
end
