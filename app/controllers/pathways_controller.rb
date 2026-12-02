# frozen_string_literal: true

# /pathways: Tech Bro's step-by-step pathways from beginner to job-ready,
# with free resources. Anyone can read them; members tick off stages.
class PathwaysController < ApplicationController
  before_action :authenticate_user!, only: :stage
  before_action :set_pathway, only: %i[show stage]

  def index
    @pathways = Pathways.all
    @progress = user_signed_in? ? PathwayProgress.where(user: current_user).group(:pathway).count : {}
  end

  def show
    @done = Pathways.done_stages(current_user, @pathway.slug)
  end

  # Ticks a stage done, or un-ticks it.
  def stage
    number = params[:number].to_i
    return head(:unprocessable_entity) unless number.between?(1, @pathway.stages.size)

    existing = PathwayProgress.find_by(user: current_user, pathway: @pathway.slug, stage: number)
    if existing
      existing.destroy
    else
      PathwayProgress.create!(user: current_user, pathway: @pathway.slug, stage: number)
      UserBadge.check!(current_user)
    end
    redirect_to pathway_path(@pathway.slug, anchor: "stage-#{number}")
  end

  private

  def set_pathway
    @pathway = Pathways.find(params[:slug]) or raise ActiveRecord::RecordNotFound
  end
end
