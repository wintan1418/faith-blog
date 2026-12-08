# frozen_string_literal: true

# Admin → Statuses: what's live now (and recently removed), with a Remove button.
class Admin::StatusesController < ApplicationController
  before_action :authenticate_admin!
  layout "admin"

  def index
    scope = params[:removed] == "1" ? Status.where.not(removed_at: nil).order(removed_at: :desc) : Status.live.order(created_at: :desc)
    @reported_ids = Report.pending.where(reportable_type: "Status").pluck(:reportable_id).to_set
    @statuses = scope.includes(:community, image_attachment: :blob, user: { profile: { avatar_attachment: :blob } }).limit(100)
  end

  def remove
    status = Status.find(params[:id])
    status.remove!(by: current_user)
    Report.pending.where(reportable: status).find_each { |r| r.review!(current_user, :resolved, "Status removed.") }
    ModerationLog.log_action(moderator: current_user, action: "removed_status", target: status, notes: params[:notes])
    redirect_back fallback_location: admin_statuses_path, notice: "Status removed. The author has been told."
  end
end
