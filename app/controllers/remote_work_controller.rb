# frozen_string_literal: true

# /remote-work: honest, dated guides to the AI-training platforms a person
# can really get work on, each with a step-by-step guide, a flyer and a
# ready write-up to share. Anyone can read them.
class RemoteWorkController < ApplicationController
  before_action :set_edition

  def index; end

  def show
    @guide = @edition.find(params[:slug]) or raise ActiveRecord::RecordNotFound
  end

  private

  def set_edition
    @edition = RemoteWork.edition
  end
end
