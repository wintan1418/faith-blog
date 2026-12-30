# frozen_string_literal: true

# Direct messages: conversations, sent and scheduled messages, and blocks.
# A block (MessageBlock, either way) also hides breaths, reposts and comments.
module User::Messaging
  extend ActiveSupport::Concern

  # Read as self.class::UNREAD_CONVERSATIONS_CAP, so User can set its own.
  UNREAD_CONVERSATIONS_CAP = 100

  included do
    has_many :scheduled_messages, foreign_key: :sender_id, dependent: :delete_all, inverse_of: :sender
    has_many :conversation_participants, dependent: :destroy
    has_many :conversations, through: :conversation_participants
    has_many :sent_messages, class_name: "Message", foreign_key: :sender_id, dependent: :destroy
    has_many :message_blocks, foreign_key: :blocker_id, dependent: :destroy
    has_many :blocked_message_users, through: :message_blocks, source: :blocked
    has_many :message_blocks_against, class_name: "MessageBlock", foreign_key: :blocked_id, dependent: :destroy
  end

  # People this user has blocked, or who blocked them (a MessageBlock either
  # way): their breaths, reposts and comments are hidden from each other.
  # A super admin can't be blocked, so only the blocks they made count for them.
  def blocked_user_ids
    @blocked_user_ids ||= begin
      mine = MessageBlock.where(blocker_id: id).pluck(:blocked_id)
      super_admin? ? mine : mine | MessageBlock.where(blocked_id: id).pluck(:blocker_id)
    end
  end

  # One query per request for "have I blocked them?" (the feed asks once per post).
  def blocking?(other)
    other.present? && blocking_ids.include?(other.id)
  end

  def blocking_ids
    @blocking_ids ||= MessageBlock.where(blocker_id: id).pluck(:blocked_id).to_set
  end

  def blocked_messages_with?(user)
    MessageBlock.between?(self, user)
  end

  def blocked_message_user?(user)
    message_blocks.exists?(blocked: user)
  end

  # Conversations with a message newer than my last read — counted the same
  # way as the inbox (not archived, deleted messages ignored) and capped:
  # badges show "99+" past 99, so there's no need to count further.
  def unread_conversations_count
    @unread_conversations_count ||= begin
      unread = conversation_participants.active
        .joins("INNER JOIN messages ON messages.conversation_id = conversation_participants.conversation_id")
        .where(messages: { deleted_at: nil })
        .where.not(messages: { sender_id: id })
        .where("conversation_participants.last_read_at IS NULL OR messages.created_at > conversation_participants.last_read_at")
        .distinct
        .select("conversation_participants.conversation_id")
        .limit(self.class::UNREAD_CONVERSATIONS_CAP)
      ConversationParticipant.from(unread, :unread).count
    end
  end
end
