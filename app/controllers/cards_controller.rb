# frozen_string_literal: true

require "rqrcode"

# The digital business card: brethreign.com/in/username. A shareable card in
# one of four layouts and eleven film palettes, with a QR code (on the back
# and full screen), "Save contact" (a vCard), a 1080x1350 share image and a
# short public summary. The member's email and WhatsApp number appear on it,
# and in the vCard, only for viewers their contact privacy settings allow
# (BrethrenCard#contact_visible_to?). Opens, saves and QR scans are counted
# for the owner (CardStats).
class CardsController < ApplicationController
  skip_before_action :authenticate_user!, raise: false
  before_action :set_member

  def show
    @owner = viewer.present? && viewer == @member
    raise ActiveRecord::RecordNotFound unless visible?

    @card_url = card_url(@member.username)
    @contact = @member.brethren_card&.visible_contact_for(viewer) || {}
    respond_to do |format|
      format.html do
        @vcf_url = vcf_url_for_app
        @qr_svg = qr_svg(card_url(@member.username, src: "qr"))
        @stats = CardStats.totals(@member) if @owner
        count(:view)
        count(:scan) if params[:src] == "qr"
      end
      format.vcf do
        count(:save)
        send_data vcard, filename: "#{@member.username}.vcf", type: "text/vcard", disposition: "attachment"
      end
    end
  end

  # The owner picks the palette, the layout and whether church shows.
  def style
    head :forbidden and return unless user_signed_in? && current_user == @member

    profile = @member.profile
    style = params[:card_style].to_s
    layout = params[:card_layout].to_s
    changes = {}
    changes[:card_style] = style if Profile::CARD_STYLES.include?(style)
    changes[:card_layout] = layout if Profile::CARD_LAYOUTS.key?(layout)
    changes[:card_show_assembly] = params[:card_show_assembly] == "1" if params.key?(:card_show_assembly)
    profile.update(changes) if changes.any?
    redirect_to card_path(@member.username), status: :see_other
  end

  # /in/username/share.png: the card as a 1080x1350 picture for stories and
  # status. Same privacy as the card page; no contact details on it.
  def share_image
    raise ActiveRecord::RecordNotFound unless visible?

    data = CardShareImage.new(@member, url: card_url(@member.username, src: "qr")).png
    expires_in 10.minutes, public: false
    send_data data, type: "image/png", disposition: "inline", filename: "#{@member.username}-brethren-card.png"
  end

  private

  def set_member
    @member = User.active.includes(:profile, :brethren_card).find_by!(username: params[:username])
  end

  # Private profiles: only the member, their connections and moderators.
  def visible?
    return true if @member.profile&.public_profile? != false || @owner
    return false unless viewer

    viewer.admin_or_moderator? || viewer.connection_with(@member)&.accepted?
  end

  # Who is looking: the signed-in member, or, for "Save contact" in the
  # apps, the member a short-lived key names. The apps fetch the vCard
  # outside the web view, without the session cookie, so the key carries
  # who asked and they get the same details they see on the page.
  def viewer
    return @viewer if defined?(@viewer)

    @viewer = if user_signed_in?
      current_user
    elsif request.format.vcf? && params[:k].present?
      id = Rails.application.message_verifier(:card_vcf).verified(params[:k].to_s, purpose: "card-#{@member.id}")
      User.active.find_by(id: id) if id
    end
  end

  # The apps' "Save contact" link. In a browser the plain link downloads the
  # file; the apps hand it to the phone (BrethreignNative), keyed to this viewer.
  def vcf_url_for_app
    return card_url(@member.username, format: :vcf) unless hotwire_native_app? && user_signed_in?

    key = Rails.application.message_verifier(:card_vcf).generate(current_user.id, purpose: "card-#{@member.id}", expires_in: 15.minutes)
    card_url(@member.username, format: :vcf, k: key)
  end

  def count(kind)
    return if @owner || impression_bot?

    CardStats.record!(owner: @member, kind: kind, viewer: viewer,
                      guest_key: (impression_viewer_key unless viewer))
  end

  def qr_svg(url)
    RQRCode::QRCode.new(url, level: :m).as_svg(color: "0b1110", shape_rendering: "crispEdges", module_size: 6,
                                               standalone: true, use_path: true, viewbox: true, svg_attributes: { class: "card-qr-svg", "aria-hidden" => "true" })
  end

  def vcard
    name = @member.display_name.presence || @member.username
    role = @member.experiences.find(&:current?)
    esc = ->(text) { text.to_s.gsub(/([\;,])/) { "\\#{Regexp.last_match(1)}" }.gsub(/\r?\n/, "\\n") }
    lines = [ "BEGIN:VCARD", "VERSION:3.0", "FN:#{esc.call(name)}", "N:#{esc.call(name)};;;;" ]
    lines << "TITLE:#{esc.call(role.title)}" if role
    lines << "ORG:#{esc.call(role.organization)}" if role
    lines << "NOTE:#{esc.call(@member.professional_headline)}" if @member.professional_headline.present?
    lines << "EMAIL;TYPE=INTERNET:#{esc.call(@contact[:email])}" if @contact[:email]
    lines << "TEL;TYPE=CELL:#{esc.call(@contact[:whatsapp])}" if @contact[:whatsapp]
    lines << "URL:#{@card_url}"
    if (site = helpers.https_href(@member.profile&.website))
      lines << "URL;TYPE=WORK:#{esc.call(site)}"
    end
    lines << "END:VCARD"
    lines.join("\r\n") + "\r\n"
  end
end
