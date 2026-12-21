# frozen_string_literal: true

# Admin → Work space: where a Brethreign Team member lands. A welcome, then
# a card for each part of the console they work in, with what it's for and
# how to do it well. Admins see every card.
class Admin::TeamController < ApplicationController
  before_action :authenticate_user!
  before_action :authenticate_staff!
  layout "admin"

  def show
    @queue = AiModerationReview.where(status: %i[pending flagged]).count
    @reports = Report.pending.count
    @testimonials = Testimonial.pending.count
    @upcoming_toons = ToonEpisode.account ? Post.scheduled.where(user: ToonEpisode.account).count : 0
  end
end
