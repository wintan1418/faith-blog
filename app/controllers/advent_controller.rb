# frozen_string_literal: true

# /advent: the Advent calendar. Open to everyone; doors open one a day.
class AdventController < ApplicationController
  def show
    @opened = Advent.opened_through
    @opened = 24 if current_user&.admin? && params[:preview].present?
    @day = params[:day].to_i.clamp(0, 24)
    @day = [ @opened, 24 ].min if @day.zero? || @day > @opened
    @door = Advent.door(@day) if @day.positive?
  end
end
