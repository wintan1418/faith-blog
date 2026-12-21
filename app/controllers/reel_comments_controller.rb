# frozen_string_literal: true

# Comments on a reel, shown in a sheet over the player (a lazy Turbo Frame).
# Anyone can read them; members write, reply (one level deep) and like; the
# writer, the reel's owner or an admin can remove one.
class ReelCommentsController < ApplicationController
  PAGE = 50

  before_action :authenticate_user!, only: %i[create destroy like]
  before_action :set_reel

  member_rate_limit to: 10, within: 1.minute, only: :create, name: "reel-comment"
  member_rate_limit to: 120, within: 1.minute, only: :like, name: "reel-comment-like", json: true

  def index
    scope = @reel.comments.visible.includes(user: { profile: { avatar_attachment: :blob } })
    # Most-liked first, then oldest; each with its replies underneath, oldest first.
    @comments = scope.top_level.order(likes_count: :desc, created_at: :asc).limit(PAGE).to_a
    @replies = scope.where(parent_id: @comments.map(&:id)).order(:created_at).group_by(&:parent_id)
    shown = @comments.map(&:id) + @replies.values.flatten.map(&:id)
    @liked_ids = user_signed_in? ? current_user.reel_comment_likes.where(reel_comment_id: shown).pluck(:reel_comment_id).to_set : Set.new
    @total = @reel.comments.visible.count
    @comment = @reel.comments.build
    render layout: false
  end

  def create
    parent = @reel.comments.visible.find_by(id: params.dig(:reel_comment, :parent_id)) if params.dig(:reel_comment, :parent_id).present?
    @comment = @reel.comments.build(user: current_user, body: params.dig(:reel_comment, :body), parent: parent)
    @liked_ids = Set.new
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

  def like
    comment = @reel.comments.visible.find(params[:id])
    like = comment.comment_likes.find_by(user: current_user)
    like ? like.destroy! : comment.comment_likes.create!(user: current_user)
    render json: { liked: like.nil?, likes: comment.reload.likes_count }
  rescue ActiveRecord::RecordNotUnique
    render json: { liked: true, likes: comment.reload.likes_count }
  end

  private

  def set_reel
    @reel = Reel.published.find(params[:reel_id])
  end
end
