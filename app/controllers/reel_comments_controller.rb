# frozen_string_literal: true

# Comments on a reel, shown in a sheet over the player (a lazy Turbo Frame).
# Anyone can read them; members write; the writer, the reel's owner or an
# admin can remove one.
class ReelCommentsController < ApplicationController
  PAGE = 50

  before_action :authenticate_user!, only: %i[create destroy]
  before_action :set_reel

  member_rate_limit to: 10, within: 1.minute, only: :create, name: "reel-comment"

  def index
    @comments = @reel.comments.visible.includes(user: { profile: { avatar_attachment: :blob } }).order(:created_at).last(PAGE)
    @comment = @reel.comments.build
    render layout: false
  end

  def create
    @comment = @reel.comments.build(user: current_user, body: params.dig(:reel_comment, :body))
    if @comment.save
      respond_to do |format|
        format.turbo_stream
        format.html { redirect_to reel_path(@reel) }
      end
    else
      respond_to do |format|
        format.turbo_stream { render turbo_stream: turbo_stream.replace("reel_comment_form", partial: "reel_comments/form", locals: { reel: @reel, comment: @comment }), status: :unprocessable_entity }
        format.html { redirect_to reel_path(@reel), alert: @comment.errors.full_messages.to_sentence }
      end
    end
  end

  def destroy
    comment = @reel.comments.find(params[:id])
    return head(:forbidden) unless comment.removable_by?(current_user)

    comment.remove! if comment.removed_at.nil?
    respond_to do |format|
      format.turbo_stream { render turbo_stream: turbo_stream.remove(comment) }
      format.html { redirect_to reel_path(@reel) }
    end
  end

  private

  def set_reel
    @reel = Reel.published.find(params[:reel_id])
  end
end
