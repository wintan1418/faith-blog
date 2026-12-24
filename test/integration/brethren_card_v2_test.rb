# frozen_string_literal: true

require "test_helper"

# Brethren Card v2: the four layouts, the palette and church choices, the QR
# that opens the card, the share picture, and the card stats.
class BrethrenCardV2Test < ActionDispatch::IntegrationTest
  BROWSER = { "User-Agent" => "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1" }.freeze

  setup do
    @ada = create_member("bc2_ada")
    @ben = create_member("bc2_ben")
    @ada.profile.update!(headline: "Product designer", assembly: "Grace Chapel", website: "https://ada.example")
    @ada.experiences.create!(title: "Designer", organization: "Lumen Pay", start_month: "2023-03", current: true)
  end

  test "new members start on the film layout with the evergreen palette" do
    assert_equal "film", @ben.profile.card_layout
    assert_equal "evergreen", @ben.profile.card_style
    assert_predicate @ben.profile, :card_show_assembly?
  end

  test "every layout draws a front and a back, with the QR on the back" do
    Profile::CARD_LAYOUTS.each_key do |layout|
      @ada.profile.update!(card_layout: layout)
      get card_path(@ada.username)
      assert_response :success
      assert_select ".bc-stage.bc--evergreen.bc-stage--#{layout}"
      assert_select ".bc-face--front.bc-#{layout} .bc-name", text: @ada.display_name
      assert_select ".bc-face--back.bc-#{layout}[aria-hidden=true]"
      assert_select ".bc-face--back .bc-qr svg path" unless layout == "pass" # the pass keeps its QR on the front
      assert_select ".bc-face--front .bc-qr svg path" if layout == "pass"
      assert_select ".bc-stage [style]", count: 0
    end
  end

  test "the owner picks layout, palette and whether church shows; bad values are ignored" do
    sign_in @ada
    get card_path(@ada.username)
    assert_select ".bc-layouts .bc-lopt", count: 4
    assert_select ".bc-lopt.is-on", text: "Film still"

    patch card_style_path(@ada.username, card_layout: "cover")
    assert_redirected_to card_path(@ada.username)
    patch card_style_path(@ada.username, card_layout: "poster", card_style: "glow")
    @ada.profile.reload
    assert_equal "cover", @ada.profile.card_layout
    assert_equal "glow", @ada.profile.card_style

    get card_path(@ada.username)
    assert_select ".bc-face--back", text: /Grace Chapel/
    patch card_style_path(@ada.username, card_show_assembly: "0")
    refute_predicate @ada.profile.reload, :card_show_assembly?
    get card_path(@ada.username)
    assert_select ".bc-stage", text: /Grace Chapel/, count: 0
    assert_select ".bc-toggle[aria-pressed=false]"

    sign_in @ben
    patch card_style_path(@ada.username, card_layout: "badge")
    assert_response :forbidden
    assert_equal "cover", @ada.profile.reload.card_layout
  end

  test "the QR opens the card and counts as a scan; opens and contact saves are counted once a day" do
    get card_path(@ada.username, src: "qr"), headers: BROWSER
    get card_path(@ada.username, src: "qr"), headers: BROWSER
    get card_path(@ada.username, format: :vcf), headers: BROWSER

    sign_in @ben
    get card_path(@ada.username), headers: BROWSER
    get card_path(@ada.username, format: :vcf), headers: BROWSER
    assert_equal({ view: 2, save: 2, scan: 1 }, CardStats.totals(@ada))

    # The owner looking at their own card doesn't count.
    sign_in @ada
    get card_path(@ada.username), headers: BROWSER
    assert_equal 2, CardStats.totals(@ada)[:view]
    assert_select "[data-testid=card-stats]", text: /2\s*people opened it/
    assert_select "[data-testid=card-stats]", text: /1\s*QR scan/
    assert_select ".bc-face--back .bc-qr" # the QR on the card itself

    get profile_views_path
    assert_select "[data-testid=pv-card-stats]", text: /2\s*contact saves/
  end

  test "the QR code encodes the card link with src=qr" do
    get card_path(@ada.username)
    qr = RQRCode::QRCode.new(card_url(@ada.username, src: "qr"), level: :m)
    assert_operator qr.modules.size, :>, 20
    assert_includes response.body, "card-qr-svg"
  end

  test "Save contact adds the website and leaves private contact details out" do
    (@ada.brethren_card || @ada.build_brethren_card).update!(whatsapp_number: "+2348000000000", email: "private@example.com", church_or_assembly: "X", occupation: "Y", bio: "Bio")
    get card_path(@ada.username, format: :vcf)
    assert_match "URL;TYPE=WORK:https://ada.example", response.body
    assert_no_match(/2348000000000|private@example.com/, response.body)
  end

  test "the share picture is a 1080x1350 PNG for every layout" do
    Profile::CARD_LAYOUTS.each_key do |layout|
      @ada.profile.update!(card_layout: layout, card_style: "ocean")
      get card_share_image_path(@ada.username)
      assert_response :success
      assert_equal "image/png", response.media_type
      image = Vips::Image.new_from_buffer(response.body, "")
      assert_equal [ 1080, 1350 ], [ image.width, image.height ]
    end
  end

  test "bots don't count" do
    get card_path(@ada.username, src: "qr"), headers: { "User-Agent" => "Googlebot/2.1 (+http://www.google.com/bot.html)" }
    assert_equal({ view: 0, save: 0, scan: 0 }, CardStats.totals(@ada))
  end

  test "a private profile's share picture is hidden like its card" do
    @ada.profile.update!(public_profile: false)
    get card_share_image_path(@ada.username)
    assert_response :not_found
  end

  test "the card says where in town and country: Ondo, Nigeria" do
    @ada.profile.update_columns(location: "Ondo, Ondo, Nigeria", country_code: "NG", city_visibility: Profile.city_visibilities[:everyone])
    Profile::CARD_LAYOUTS.each_key do |layout|
      @ada.profile.update_columns(card_layout: layout)
      get card_path(@ada.username), headers: BROWSER
      assert_select ".bc-face", text: /Ondo, Nigeria/
      assert_no_match(/Ondo, Ondo/, css_select(".bc-face").text)
    end
  end

  test "the wallet pass has its header, name on the strip, fields and barcode" do
    @ada.profile.update_columns(card_layout: "pass", location: "Atlanta, Georgia, United States", country_code: "US",
                                city_visibility: Profile.city_visibilities[:everyone])
    get card_path(@ada.username), headers: BROWSER
    assert_select ".bc-face--front .bc-pass-hd .bc-pass-brand", text: /Brethren Card/
    assert_select ".bc-face--front .bc-pass-strip .bc-name", text: @ada.display_name
    assert_select ".bc-face--front .bc-pass-row", text: /Designer/
    assert_select ".bc-face--front .bc-pass-row", text: /Atlanta, United States/
    assert_select ".bc-face--front .bc-pass-row", text: /Lumen Pay/
    assert_select ".bc-face--front .bc-pass-code .bc-qr svg"
    assert_select ".bc-face--back .bc-pass-list dd", text: /ada.example/
  end

  test "a hidden city stays hidden on the card" do
    @ada.profile.update_columns(location: "Ondo, Ondo, Nigeria", country_code: "NG", city_visibility: Profile.city_visibilities[:only_me])
    get card_path(@ada.username), headers: BROWSER
    assert_select ".bc-face", text: /Ondo/, count: 0
  end
end
