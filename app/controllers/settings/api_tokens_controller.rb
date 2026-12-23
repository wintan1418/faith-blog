# frozen_string_literal: true

# Settings > API: personal tokens for posting from other tools (GoHighLevel,
# Zapier, Make, scripts). A new token is shown once, on the page that made
# it, and never again: only its digest is kept.
class Settings::ApiTokensController < ApplicationController
  before_action :authenticate_user!

  def index
    load_tokens
    @api_token = ApiToken.new
  end

  def create
    page = current_user.postable_pages.find { |p| p.id == params.dig(:api_token, :page_id).to_i }
    @new_token = ApiToken.issue!(user: current_user, name: params.dig(:api_token, :name).to_s.strip, page: page,
                                 access: params.dig(:api_token, :access))
    load_tokens
    @api_token = ApiToken.new
    render :index, status: :created
  rescue ActiveRecord::RecordInvalid => e
    load_tokens
    @api_token = e.record
    render :index, status: :unprocessable_entity
  end

  def destroy
    token = current_user.api_tokens.active.find(params[:id])
    token.revoke!
    redirect_to settings_api_tokens_path, status: :see_other, notice: "\"#{token.name}\" no longer works."
  end

  private

  def load_tokens
    @tokens = current_user.api_tokens.active.includes(:page).newest_first
  end
end
