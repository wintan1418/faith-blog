# frozen_string_literal: true

require "csv"

# Admin → Ambassadors: volunteers from the /ambassadors campaign, by nation.
# Personal data (emails, phone numbers), so admins only.
class Admin::AmbassadorApplicationsController < ApplicationController
  before_action :authenticate_admin!
  layout "admin"

  def index
    scope = AmbassadorApplication.newest_first
    scope = scope.where(country: params[:country]) if params[:country].present?
    respond_to do |format|
      format.html do
        @counts = AmbassadorApplication.country_counts
        @pagy, @applications = pagy(scope, items: 100)
      end
      format.csv do
        send_data csv_for(scope), filename: "brethreign-ambassadors-#{Date.current.iso8601}.csv", type: "text/csv"
      end
    end
  end

  def update
    application = AmbassadorApplication.find(params[:id])
    application.update!(status: params.require(:status)) if AmbassadorApplication.statuses.key?(params[:status])
    redirect_back fallback_location: admin_ambassador_applications_path, notice: "Updated."
  end

  private

  def csv_for(scope)
    CSV.generate do |csv|
      csv << %w[date name email whatsapp country city reach message source status]
      scope.find_each do |a|
        csv << [ a.created_at.to_date, a.name, a.email, a.phone, a.country_name, a.city, a.reach_names.join("; "), a.message, a.source, a.status ]
      end
    end
  end
end
