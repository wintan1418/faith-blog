# frozen_string_literal: true

class CommentsController < ApplicationController
  include GifParams

  before_action :authenticate_user!
  member_rate_limit to: 10, within: 1.minute, only: %i[create reply], name: "comment-burst"
  member_rate_limit to: 120, within: 1.hour, only: %i[create reply], name: "comment-hourly"
  before_action :set_post
  before_action :set_comment, only: [ :update, :destroy, :reply ]
  before_action :authorize_comment!, only: [ :update, :destroy ]
  before_action :enforce_comment_rate_limit!, only: [ :create, :reply ]
  before_action :refuse_if_blocked!, only: [ :create, :reply ]

  def create
    return redirect_to(@post, alert: "Comments are disabled for this post.") unless @post.allow_comments?

    @comment = @post.comments.build(comment_params.merge(gif_params(:comment)))
    @comment.user = current_user

    verdict = Ai::Moderation::CommentGatekeeper.call(comment: @comment)
    apply_verdict_to_comment(@comment, verdict)

    if @comment.save
      verdict.persist_review!(@comment)
      if @comment.moderation_approved?
        create_notification
        notify_thread_participants(@comment)
      end

      respond_to do |format|
        if from_inline_thread?
          format.turbo_stream { render :create_inline }
          format.html { redirect_to inline_thread_post_path(@post) }
        else
          format.html { redirect_to @post, notice: "Comment added!" }
          format.turbo_stream
        end
      end
    else
      respond_to do |format|
        if from_inline_thread?
          format.turbo_stream { render :create_inline_error, status: :unprocessable_entity }
          format.html { redirect_to inline_thread_post_path(@post) }
        else
          format.html { redirect_to @post, alert: "Unable to add comment." }
          format.turbo_stream { render turbo_stream: turbo_stream.replace("comment_form", partial: "comments/form", locals: { post: @post, comment: @comment }) }
        end
      end
    end
  end

  def from_inline_thread?
    request.headers["Turbo-Frame"].to_s.start_with?("thread_")
  end

  def reply
    return redirect_to(@post, alert: "Comments are disabled for this post.") unless @post.allow_comments?

    @reply = @post.comments.build(comment_params.merge(gif_params(:comment)))
    @reply.user = current_user
    # Like LinkedIn: one level of replies. Answering a reply joins the same
    # chain and @mentions the person, so the thread never runs off a phone.
    @reply.parent_comment = @comment.thread_root
    mention_replied_to(@reply)

    verdict = Ai::Moderation::CommentGatekeeper.call(comment: @reply)
    apply_verdict_to_comment(@reply, verdict)

    if @reply.save
      verdict.persist_review!(@reply)
      if @reply.moderation_approved?
        create_reply_notification
        notify_thread_participants(@reply, replied_to: @comment)
      end

      respond_to do |format|
        if from_inline_thread?
          @comment = @reply   # so create_inline.turbo_stream.erb has @comment too
          format.turbo_stream { render :create_inline }
          format.html { redirect_to inline_thread_post_path(@post) }
        else
          format.html { redirect_to @post, notice: "Reply added!" }
          format.turbo_stream
        end
      end
    else
      respond_to do |format|
        if from_inline_thread?
          @comment = @reply
          format.turbo_stream { render :create_inline_error, status: :unprocessable_entity }
          format.html { redirect_to inline_thread_post_path(@post) }
        else
          format.html { redirect_to @post, alert: "Unable to add reply." }
          format.turbo_stream
        end
      end
    end
  end

  def update
    @comment.assign_attributes(comment_params)
    recheck_edited_comment(@comment) if @comment.rich_text_content&.changed?

    if @comment.save
      @comment.mark_as_edited!
      @edit_verdict.persist_review!(@comment) if @edit_verdict && !@edit_verdict.allow?
      # Mentions are processed in after_save callback, no need to call again
      respond_to do |format|
        if from_inline_thread?
          format.turbo_stream { render :update_inline }
          format.html { redirect_back fallback_location: @post, notice: "Comment updated!" }
        else
          format.html { redirect_to @post, notice: "Comment updated!" }
          format.turbo_stream
        end
      end
    else
      respond_to do |format|
        format.html { redirect_back fallback_location: @post, alert: "Unable to update comment." }
        format.turbo_stream
      end
    end
  end

  def destroy
    @comment.soft_delete!
    respond_to do |format|
      if from_inline_thread?
        format.turbo_stream { render :update_inline }
        format.html { redirect_back fallback_location: @post, notice: "Comment deleted." }
      else
        format.html { redirect_to @post, notice: "Comment deleted." }
        format.turbo_stream
      end
    end
  end

  private

  def set_post
    @post = Post.friendly.find(params[:post_id])
    # Drafts / scheduled / held breaths can't be commented on (or probed) by
    # anyone who can't see them.
    raise ActiveRecord::RecordNotFound unless @post.visible_to?(current_user)
  end

  # Mirror the breath rate limit: a freshly-created, flagged account can post
  # at most 10 comments an hour so it can't sidestep the post throttle by
  # flooding the comment threads instead.
  def enforce_comment_rate_limit!
    profile = current_user.risk_profile
    return unless profile

    fresh_account = current_user.created_at && current_user.created_at > 24.hours.ago
    risky = profile.respond_to?(:at_least?) && profile.at_least?(:watch)
    return unless fresh_account && risky

    recent_count = current_user.comments.where("created_at > ?", 1.hour.ago).count
    return if recent_count < 10

    redirect_to @post, alert: "Slow down — new accounts are limited to 10 comments an hour. Try again shortly."
  end

  def set_comment
    @comment = @post.comments.find(params[:id])
  end

  # No commenting on the breath of someone you've blocked (or who blocked you),
  # nor replying to their comment.
  #
  # Except when the author is hidden: an anonymous breath, or its author's
  # own comments under it ("Anonymous (author)"). Refusing there would tell
  # anyone who blocks a suspect whether that suspect wrote it, so those
  # answer exactly as for anyone else.
  def refuse_if_blocked!
    people = []
    people << @post.user_id unless @post.anonymous?
    people << @comment.user_id if @comment && !@comment.masked_author?
    people = people.compact.uniq - [ current_user.id ]
    return unless people.any? { |id| MessageBlock.between?(current_user, id) }

    message = "You can't comment here."
    respond_to do |format|
      format.html { redirect_to @post, alert: message }
      format.turbo_stream do
        flash.now[:alert] = message
        render turbo_stream: turbo_stream.update("flash_messages", partial: "shared/flash"), status: :forbidden
      end
      format.any { head :forbidden }
    end
  end

  def comment_params
    params.expect(comment: [ :content ])
  end

  def apply_verdict_to_comment(comment, verdict)
    if verdict.block?
      comment.moderation_status = :blocked
      comment.moderation_blocked_reason = verdict.reason
    elsif verdict.hold?
      comment.moderation_status = :pending_review
    else
      comment.moderation_status = :approved
    end
  end

  # An edit gets the same look as a new comment. It can hold or block the
  # comment, but never releases one that's already held or blocked.
  def recheck_edited_comment(comment)
    verdict = @edit_verdict = Ai::Moderation::CommentGatekeeper.call(comment: comment)
    return unless comment.moderation_approved?

    if verdict.block?
      comment.moderation_status = :blocked
      comment.moderation_blocked_reason = verdict.reason
    elsif verdict.hold?
      comment.moderation_status = :pending_review
    end
  end

  def authorize_comment!
    unless @comment.user == current_user || current_user.admin_or_moderator?
      redirect_to @post, alert: "You're not authorized to perform this action."
    end
  end

  def create_notification
    return if @post.user == current_user

    Notification.create(
      user: @post.user,
      actor: current_user,
      notifiable: @comment,
      notification_type: :new_comment
    )
  end

  def mention_replied_to(reply)
    return if @comment.parent_comment_id.nil? || @comment.user.nil? || @comment.user == current_user
    # "@theirname" on a reply to the masked author would unmask them.
    return if @comment.masked_author?

    handle = "@#{@comment.user.username}"
    text = reply.content.to_plain_text.to_s
    reply.content = "#{handle} #{text}" unless text.include?(handle)
  end

  def create_reply_notification
    return if @comment.user == current_user

    Notification.create(
      user: @comment.user,
      actor: current_user,
      notifiable: @reply,
      notification_type: :comment_reply
    )
  end

  # A thread gained a new voice: alert everyone else who has spoken in it
  # so they can come back and add theirs. The post author is already
  # covered by :new_comment and a replied-to author by :comment_reply.
  def notify_thread_participants(new_comment, replied_to: nil)
    return unless @post.threaded?

    skip_ids = [ current_user.id, @post.user_id, replied_to&.user_id ].compact
    @post.comments.active.where.not(user_id: skip_ids)
         .distinct.pluck(:user_id).each do |participant_id|
      Notification.create(
        user_id: participant_id,
        actor: current_user,
        notifiable: new_comment,
        notification_type: :thread_new_voice
      )
    end
  end
end
