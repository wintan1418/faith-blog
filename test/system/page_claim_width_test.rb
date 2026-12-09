# frozen_string_literal: true

require "application_system_test_case"

# The claim page a leader opens, and the admin's Prepare a page form, fit a
# 390px phone; a signed-in leader claims in one tap.
class PageClaimWidthTest < ApplicationSystemTestCase
  include Warden::Test::Helpers

  SHOTS = ENV["CLAIM_SHOTS_DIR"]
  SEEN = { welcomed_at: Time.current, tour_completed_at: Time.current, onboarding_dismissed_at: Time.current }.freeze

  teardown { Warden.test_reset! }

  def phone!
    page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride", width: 390, height: 844, deviceScaleFactor: 2, mobile: true)
  end

  def fits!
    assert_operator page.evaluate_script("document.documentElement.scrollWidth"), :<=, 391
  end

  def shot(name)
    return if SHOTS.blank?

    sleep 5 # let the launch animation finish
    page.save_screenshot(File.join(SHOTS, "#{name}.png"))
  end

  setup do
    ENV["AI_MODERATION_STUB"] = "1"
    @boss = create_member("claim_sys_boss", role: :super_admin, **SEEN)
    prep = PagePreparation.new(prepared_by: @boss, leader_name: "Harry Bryans",
                               page_attrs: { name: "Growing Faith Together", handle: "growingfaithsys", category: "ministry",
                                             tagline: "Growing faith across generations",
                                             about: "Encouraging, equipping and empowering families and churches to raise strong and resilient disciples of Jesus.",
                                             location: "Tournai, Belgium", website: "https://example.org",
                                             socials: { "youtube" => "https://youtube.com/@example" } },
                               drafts: [ { text: "Free Advent Poster Pack for your family, church and ministry 🎄" } ])
    assert prep.save
    @claim = prep.claim
  end

  test "a guest sees the claim page on a phone" do
    phone!
    visit page_claim_path(token: @claim.token)
    assert_selector "h1", text: "Harry"
    assert_selector "[data-testid=page-claim-signup]"
    fits!
    shot("claim-phone-guest")
    if SHOTS.present?
      page.driver.browser.execute_cdp("Emulation.clearDeviceMetricsOverride")
      page.current_window.resize_to(1280, 1000)
      visit page_claim_path(token: @claim.token)
      shot("claim-desktop-guest")
    end
  end

  test "a signed-in leader claims in one tap and lands on their page with the draft waiting" do
    harry = create_member("claim_sys_harry", **SEEN)
    login_as harry, scope: :user
    phone!
    visit page_claim_path(token: @claim.token)
    click_on "Claim your page"
    assert_selector "[data-testid=page-drafts]", text: "first post is ready"
    fits!
    shot("claimed-phone")
  end

  test "the admin's Prepare a page form fits a phone" do
    login_as @boss, scope: :user
    phone!
    visit new_admin_prepared_page_path
    assert_selector "[data-testid=prepare-page-form]"
    fits!
    visit admin_prepared_page_path(@claim.page)
    assert_selector "[data-testid=claim-url]"
    fits!
    shot("admin-claim-link-phone")
  end

  test "signed in, the claim button sits above the fold on a phone" do
    harry = create_member("claim_sys_fold", **SEEN)
    login_as harry, scope: :user
    phone!
    visit page_claim_path(token: @claim.token)
    button = find("[data-testid=page-claim-button]")
    bottom = page.evaluate_script("arguments[0].getBoundingClientRect().bottom", button)
    assert_operator bottom, :<=, 844, "the Claim button should be visible without scrolling"
    fits!
    shot("claim-phone-signed-in")
  end

  test "the owner's drafts card and the visitor's page header fit a phone" do
    harry = create_member("claim_sys_owner", **SEEN)
    @claim.claim!(harry)
    login_as harry, scope: :user
    phone!
    visit org_page_path(@claim.page)
    assert_selector "[data-testid=page-draft]"
    fits!
    shot("drafts-owner-phone")
    page.execute_script("document.documentElement.classList.add('theme-dark'); document.body.classList.add('theme-dark')")
    shot("drafts-owner-phone-dark")

    logout(:user)
    visit org_page_path(@claim.page)
    assert_no_selector "[data-testid=page-drafts]"
    logo = page.evaluate_script(<<~JS)
      (() => {
        const logo = document.querySelector('.pg-hero-logo'), cover = document.querySelector('.pg-cover')
        const at = logo.getBoundingClientRect(), x = at.left + at.width / 2, y = at.top + 6
        return { onTop: logo.contains(document.elementFromPoint(x, y)) || document.elementFromPoint(x, y) === logo }
      })()
    JS
    assert logo["onTop"], "the logo should sit on top of the cover's edge"
    fits!
    shot("page-header-guest-phone")
  end
end
