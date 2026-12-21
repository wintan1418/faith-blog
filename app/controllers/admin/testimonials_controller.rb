# frozen_string_literal: true

# Admin → Testimonials: approve what members wrote for the homepage wall,
# feature the best, hide the rest.
class Admin::TestimonialsController < ApplicationController
  before_action :authenticate_staff! # the whole Brethreign Team approves testimonials
  layout "admin"

  def index
    scope = Testimonial.includes(user: { profile: { avatar_attachment: :blob } })
    @pending = scope.pending.order(updated_at: :desc)
    @approved = scope.approved.order(featured: :desc, approved_at: :desc)
    @hidden = scope.hidden.order(updated_at: :desc).limit(50)
    @live = Testimonial.for_homepage.size
  end

  def update
    testimonial = Testimonial.find(params[:id])
    case params[:decision]
    when "approve" then testimonial.approve!
    when "feature" then testimonial.approve!(featured: true)
    when "unfeature" then testimonial.update!(featured: false)
    when "hide" then testimonial.update!(status: :hidden, featured: false)
    else return head(:unprocessable_entity)
    end
    redirect_to admin_testimonials_path, notice: "Saved."
  end
end
