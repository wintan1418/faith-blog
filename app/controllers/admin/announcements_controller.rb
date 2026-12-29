# frozen_string_literal: true

class Admin::AnnouncementsController < ApplicationController
  before_action -> { authenticate_staff_area!(:social) } # admins, and the team's social media person
  before_action :set_announcement, only: [ :destroy ]
  layout "admin"

  def index
    @announcements = Announcement.with_attached_demos.with_attached_demo_posters.order(created_at: :desc).limit(50)
  end

  def new
    @announcement = Announcement.new(kind: :release, kicker: "Just shipped")
  end

  def create
    @announcement = Announcement.new(announcement_params)
    if @announcement.save
      redirect_to admin_announcements_path, notice: "Announcement published."
    else
      render :new, status: :unprocessable_entity
    end
  end

  def destroy
    @announcement.destroy
    redirect_to admin_announcements_path, notice: "Announcement removed."
  end

  private

  def set_announcement
    @announcement = Announcement.find(params[:id])
  end

  def announcement_params
    params.expect(announcement: [ :kind, :title, :kicker, :body, :published_at, :expires_at, demos: [], demo_posters: [] ])
  end
end
