# frozen_string_literal: true

# Replies in the thread under a community post. Members only, and only
# under posts they can see.
class CommunityRepliesController < ApplicationController
  include CommunityScope

  before_action :authenticate_user!
  before_action :set_community_and_require_membership!
  before_action :set_breath

  def create
    reply = @breath.replies.build(user: current_user, body: nested_param(:community_reply, :body).to_s)
    if reply.save
      respond_to do |format|
        # The message again with its thread open and the new reply in it.
        format.turbo_stream do
          load_stream_context
          render turbo_stream: turbo_stream.replace("cw-post-#{@breath.id}", partial: "communities/post",
                                                                             locals: { breath: with_post_parts(@community.breaths).find(@breath.id), open_thread: true })
        end
        format.html { redirect_to back, notice: "Reply sent." }
      end
    else
      respond_to do |format|
        # Say why under the reply box; the words stay where they are.
        format.turbo_stream do
          render turbo_stream: turbo_stream.update("reply-error-#{@breath.id}", reply.errors.full_messages.to_sentence), status: :unprocessable_content
        end
        format.html { redirect_to back, alert: reply.errors.full_messages.to_sentence }
      end
    end
  end

  def update
    reply = @breath.replies.find(params[:id])
    return redirect_to(back, alert: "You can only edit your own replies.") unless reply.user_id == current_user.id

    if reply.update(body: nested_param(:community_reply, :body).to_s, edited_at: Time.current)
      redirect_to back, notice: "Reply updated."
    else
      redirect_to back, alert: reply.errors.full_messages.to_sentence
    end
  end

  def destroy
    reply = @breath.replies.find(params[:id])
    return redirect_to(back, alert: "You can only remove your own replies.") unless reply.user_id == current_user.id || community_staff?

    reply.destroy
    redirect_to back, notice: "Reply removed."
  end

  private

  def set_breath
    @breath = visible_breaths.find(params[:breath_id])
  end

  def back = community_path(@community, channel: params[:channel].presence, anchor: "cw-post-#{@breath.id}")
end
