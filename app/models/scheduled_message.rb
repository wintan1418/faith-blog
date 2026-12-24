# frozen_string_literal: true

# A chat message written now and sent later, usually in the other person's
# morning. SendScheduledMessageJob delivers it at send_at; a sweep every few
# minutes catches any job lost to a deploy. Delivery goes through the normal
# Message, so blocks, moderation, broadcasts and notifications all apply.
class ScheduledMessage < ApplicationRecord
  MAX_AHEAD = 30.days
  MAX_PENDING = 50
  MORNING_HOUR = 8

  belongs_to :conversation
  belongs_to :sender, class_name: "User"
  belongs_to :message, optional: true

  enum :status, { pending: 0, sent: 1, cancelled: 2, failed: 3 }

  validates :body, presence: true, length: { maximum: 4_000 }
  validates :send_at, presence: true
  validate :send_at_ahead, if: -> { pending? && will_save_change_to_send_at? }
  validate :sender_is_participant, on: :create
  validate :not_too_many_pending, on: :create

  scope :due, ->(now = Time.current) { pending.where(send_at: ..now) }
  scope :upcoming, -> { pending.order(:send_at) }

  after_commit :enqueue_delivery, if: -> { pending? && (saved_change_to_send_at? || saved_change_to_id?) }

  # The next 8 am in this zone (today if it's still before 8, else tomorrow).
  def self.next_morning(zone, now = Time.current)
    local = now.in_time_zone(zone)
    morning = local.change(hour: MORNING_HOUR, min: 0, sec: 0)
    morning > local ? morning : morning + 1.day
  end

  def recipient = conversation.other_participant_for(sender)

  # Sends it now if it's due (or `now: true` for "Send now"). Locks the row so
  # the job and the sweep can't both send it.
  def deliver!(now: false)
    with_lock do
      next unless pending?
      next if !now && send_at > Time.current

      sent_message = conversation.messages.create(sender: sender, body: body)
      if sent_message.persisted?
        update_columns(status: self.class.statuses[:sent], message_id: sent_message.id, sent_at: Time.current, updated_at: Time.current)
        show_sent_to_sender(sent_message)
      else
        update_columns(status: self.class.statuses[:failed], failure_reason: sent_message.errors.full_messages.to_sentence.first(250),
                       updated_at: Time.current)
      end
      sent_message
    end
  end

  def cancel!
    update!(status: :cancelled) if pending?
  end

  private

  # The sender's open thread and inbox: the waiting bubble becomes the real
  # message (Message only broadcasts to the other participants).
  def show_sent_to_sender(sent_message)
    dom = ActionView::RecordIdentifier.dom_id(self)
    Turbo::StreamsChannel.broadcast_remove_to([ conversation, sender_id, :messages ], target: dom)
    Turbo::StreamsChannel.broadcast_append_to([ conversation, sender_id, :messages ], target: "messages",
                                              partial: "conversations/message",
                                              locals: { message: sent_message, viewer_id: sender_id })
    Turbo::StreamsChannel.broadcast_remove_to([ sender, :inbox ], target: ActionView::RecordIdentifier.dom_id(self, :inbox))
  rescue StandardError => e
    Rails.logger.error("[ScheduledMessage##{id}] live update failed: #{e.class}: #{e.message}")
  end

  def enqueue_delivery
    SendScheduledMessageJob.set(wait_until: send_at).perform_later(id)
  end

  def send_at_ahead
    return unless send_at

    errors.add(:send_at, "must be in the future") if send_at <= 1.minute.from_now
    errors.add(:send_at, "can be at most 30 days ahead") if send_at > MAX_AHEAD.from_now
  end

  def sender_is_participant
    return unless conversation && sender

    errors.add(:base, "You can only schedule messages in your own chats") unless conversation.conversation_participants.exists?(user_id: sender.id)
  end

  def not_too_many_pending
    return unless sender

    errors.add(:base, "You have #{MAX_PENDING} messages waiting already") if ScheduledMessage.pending.where(sender: sender).count >= MAX_PENDING
  end
end
