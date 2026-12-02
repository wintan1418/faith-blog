# frozen_string_literal: true

# "Share your story": a member writes (or edits) what Brethreign means to them.
# Staff approve it before it can appear on the homepage.
class TestimonialsController < ApplicationController
  before_action :authenticate_user!
  before_action :ensure_allowed

  def edit
    @testimonial = current_user.testimonial || current_user.build_testimonial
    @testimonial.byline ||= @testimonial.suggested_byline
  end

  def update
    @testimonial = current_user.testimonial || current_user.build_testimonial
    @testimonial.assign_attributes(params.require(:testimonial).permit(:body, :byline))
    @testimonial.status = :pending if @testimonial.hidden?
    if @testimonial.save
      redirect_to testimonial_path, notice: "Thank you! We'll read it and it may appear on our homepage."
    else
      render :edit, status: :unprocessable_entity
    end
  end

  private

  # Adults in good standing only: the homepage shows their name and photo.
  def ensure_allowed
    redirect_to feed_path, alert: "Sharing a story isn't available on this account." unless current_user.can_invite_by_link?
  end
end
