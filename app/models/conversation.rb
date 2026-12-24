# frozen_string_literal: true

class Conversation < ApplicationRecord
  has_many :conversation_participants, dependent: :destroy
  has_many :participants, through: :conversation_participants, source: :user
  has_many :scheduled_messages, dependent: :delete_all
  has_many :messages, dependent: :destroy

  scope :recent, -> { order(Arel.sql("COALESCE(last_message_at, conversations.created_at) DESC")) }

  def self.between(user, other_user)
    joins(:conversation_participants)
      .where(conversation_participants: { user_id: [ user.id, other_user.id ] })
      .group("conversations.id")
      .having("COUNT(DISTINCT conversation_participants.user_id) = 2")
      .first
  end

  def self.find_or_create_between!(user, other_user)
    existing = between(user, other_user)
    return existing if existing

    # There is no DB-level uniqueness on the *pair* of participants (the unique
    # index is per participant row), so two simultaneous first-messages could
    # otherwise create two conversations for the same pair. Serialize creation
    # on a per-pair Postgres advisory lock and re-check inside it.
    lock_a, lock_b = [ user.id, other_user.id ].minmax
    transaction do
      connection.execute("SELECT pg_advisory_xact_lock(#{lock_a.to_i}, #{lock_b.to_i})")

      existing = between(user, other_user)
      next existing if existing

      conversation = create!
      conversation.conversation_participants.create!(user: user)
      conversation.conversation_participants.create!(user: other_user)
      conversation
    end
  end

  def other_participant_for(user)
    # Use the participants already loaded with the list (one query for all rows), if any.
    participants = conversation_participants.loaded? ? conversation_participants : conversation_participants.includes(:user)
    participants.map(&:user).compact.detect { |participant| participant.id != user.id }
  end

  # Whether the two people in this chat are accepted connections.
  def participants_connected?
    first, second = conversation_participants.map(&:user)
    first && second ? ConnectionRequest.connected?(first, second) : false
  end

  def participant_for(user)
    conversation_participants.find_by(user: user)
  end

  def mark_read_for!(user)
    participant_for(user)&.mark_read!
    broadcast_read_receipts
    user.broadcast_unread_counts
  end

  def unread_for?(user)
    participant_for(user)&.unread? || false
  end

  def unread_count_for(user)
    participant = participant_for(user)
    return 0 unless participant

    scope = messages.visible.where.not(sender_id: user.id)
    if participant.last_read_at.present?
      scope = scope.where("created_at > ?", participant.last_read_at)
    end
    scope.count
  end

  def blocked_for?(user)
    other_user = other_participant_for(user)
    other_user.present? && MessageBlock.between?(user, other_user)
  end

  def read_by_other?(message)
    reader = conversation_participants.where.not(user_id: message.sender_id).first
    reader&.last_read_at.present? && reader.last_read_at >= message.created_at
  end

  def broadcast_read_receipts
    conversation_participants.find_each do |participant|
      broadcast_replace_later_to(
        [ self, participant.user_id, :read_receipt ],
        target: "read_receipt",
        partial: "conversations/read_receipt",
        locals: { conversation: self, viewer_id: participant.user_id }
      )
    end
  end
end
