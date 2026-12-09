# frozen_string_literal: true

# Admin → Outreach → Prepare a page: set up a page for a church, ministry or
# organisation (hidden until claimed), add its first posts as drafts, and get
# a private claim link for its leader. Super admins only.
class Admin::PreparedPagesController < ApplicationController
  before_action :authenticate_super_admin!
  before_action :set_page, only: %i[show revoke new_link]
  member_rate_limit to: 20, within: 1.hour, only: :create, name: "prepare-page"
  layout "admin"

  def new
    @page = Page.new(category: "ministry")
  end

  def create
    prep = PagePreparation.new(prepared_by: current_user, page_attrs: page_params, leader_name: params[:leader_name],
                               keep_helper: params[:keep_helper], drafts: draft_params)
    if prep.save
      redirect_to admin_prepared_page_path(prep.page), notice: "#{prep.page.name} is ready. Send the claim link to its leader."
    else
      @page = prep.page
      render :new, status: :unprocessable_entity
    end
  end

  def show
    @claim = @page.claims.recent.first
    @host = Rails.application.config.action_mailer.default_url_options&.dig(:host) || "brethreign.com"
  end

  def revoke
    @page.claims.live.update_all(revoked_at: Time.current)
    redirect_to admin_prepared_page_path(@page), notice: "Link switched off."
  end

  def new_link
    return redirect_to(admin_prepared_page_path(@page), alert: "This page has been claimed.") unless @page.prepared?

    PagePreparation.new_link!(@page, by: current_user)
    redirect_to admin_prepared_page_path(@page), notice: "New link ready. The old one no longer works."
  end

  private

  def set_page
    @page = Page.find_by_handle!(params[:handle])
  end

  def page_params
    attrs = params.expect(page: [ :name, :handle, :category, :tagline, :about, :website, :location, :logo, :cover,
                                  { socials: Page::SOCIAL_NETWORKS.keys } ])
    attrs.to_h.compact_blank
  end

  def draft_params
    Array(params[:drafts]&.values).map { |d| { text: d[:text].to_s, image: d[:image].presence } }
  end
end
