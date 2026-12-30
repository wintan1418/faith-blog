# frozen_string_literal: true

class LikesController < ApplicationController
  before_action :authenticate_user!
  member_rate_limit to: 60, within: 1.minute, only: %i[create destroy], name: "reactions"
  before_action :set_likeable

  def create
    @like = current_user.likes.find_or_initialize_by(likeable: @likeable)
    new_reaction = @like.new_record?

    emoji = params[:reaction_emoji].to_s.strip
    if emoji.present?
      @like.reaction_emoji = emoji
      @like.reaction_type  = Like.enum_for_emoji(emoji)
    else
      enum = params[:reaction_type] || :amen
      @like.reaction_type  = enum
      @like.reaction_emoji = Like.reaction_emoji(enum)
    end

    saved = begin
      @like.save
    rescue ActiveRecord::RecordNotUnique
      # A double tap: the other request made this reaction a moment ago.
      # Same outcome they asked for, so it's a success (and no second notification).
      new_reaction = false
      true
    end

    if saved
      @likeable.reload
      create_notification if new_reaction
      broadcast_message_reaction(@likeable) if @likeable.is_a?(Message)
      respond_to do |format|
        format.html { redirect_back fallback_location: root_path }
        format.turbo_stream
      end
    else
      redirect_back fallback_location: root_path, alert: "Unable to add reaction."
    end
  end

  def destroy
    @like = current_user.likes.find_by(likeable: @likeable)

    if @like&.destroy
      @likeable.reload
      broadcast_message_reaction(@likeable) if @likeable.is_a?(Message)
      respond_to do |format|
        format.html { redirect_back fallback_location: root_path }
        format.turbo_stream
      end
    else
      redirect_back fallback_location: root_path, alert: "Unable to remove reaction."
    end
  end

  private

  def set_likeable
    @likeable_type = params[:likeable_type].to_s.classify
    @likeable_id = params[:likeable_id]

    likeable_class = { "Post" => Post, "Comment" => Comment, "Message" => Message, "BotItem" => BotItem }[@likeable_type]
    raise ActiveRecord::RecordNotFound unless likeable_class

    @likeable = likeable_class.find(@likeable_id)
    raise ActiveRecord::RecordNotFound unless likeable_visible_to_current_user?(@likeable)
  rescue ActiveRecord::RecordNotFound
    redirect_back fallback_location: root_path, alert: "Invalid content."
  end

  # Don't let people react to things they aren't allowed to see: messages in
  # conversations they aren't part of (an IDOR that also broadcast the reaction
  # into a private chat), or posts/comments still held for moderation.
  def likeable_visible_to_current_user?(likeable)
    case likeable
    when Message
      likeable.conversation.conversation_participants.exists?(user_id: current_user.id)
    when Post, Comment
      likeable.visible_to?(current_user) && !blocked_author?(likeable)
    when BotItem
      likeable.visible_to?(current_user)
    else
      true
    end
  end

  # Blocked either way: no reacting to each other's breaths or comments. An
  # anonymous breath stays open, since refusing would show who wrote it.
  def blocked_author?(likeable)
    return false if likeable.try(:anonymous?)

    current_user.blocked_user_ids.include?(likeable.user_id)
  end

  def create_notification
    return unless @likeable.is_a?(Post) || @likeable.is_a?(Comment) # bots and chats don't get notified
    return if @likeable.user == current_user
    return if MessageBlock.between?(current_user, @likeable.user) # (Notification also refuses it)

    notification_type = @likeable.is_a?(Post) ? :post_liked : :comment_liked

    Notification.create(
      user: @likeable.user,
      actor: current_user,
      notifiable: @like,
      notification_type: notification_type
    )
  end

  # Push the updated message bubble to every participant's existing
  # cable subscription on [conversation, user_id, :messages] so reactions
  # appear live for both sides without a page refresh.
  def broadcast_message_reaction(message)
    message.conversation.conversation_participants.find_each do |participant|
      Turbo::StreamsChannel.broadcast_replace_later_to(
        [ message.conversation, participant.user_id, :messages ],
        target: ActionView::RecordIdentifier.dom_id(message),
        partial: "conversations/message",
        locals: { message: message, viewer_id: participant.user_id }
      )
    end
  end
end
