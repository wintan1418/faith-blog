# frozen_string_literal: true

# Send later: schedule a chat message, then edit, send now or cancel it from
# the thread or the list at the top of the inbox. Text only for now.
class ScheduledMessagesController < ApplicationController
  before_action :authenticate_user!
  before_action :set_conversation, only: :create
  before_action :set_scheduled_message, except: :create

  def create
    return reply_with_error("Photos, files and voice notes can't be scheduled yet. Send them now, or remove them to schedule the words.") if attachments?

    @scheduled = @conversation.scheduled_messages.build(sender: current_user, body: optional_params(:message)[:body].to_s.strip,
                                                        send_at: chosen_send_at)
    return reply_with_error(@scheduled.errors.full_messages.to_sentence) unless @scheduled.save

    respond_to do |format|
      format.html { redirect_to conversation_path(@conversation), notice: "Scheduled for #{scheduled_when(@scheduled)}." }
      format.turbo_stream
    end
  end

  def update
    changes = optional_params(:scheduled_message)
    @scheduled.assign_attributes(body: changes[:body].to_s.strip.presence || @scheduled.body,
                                 send_at: parse_time(changes[:send_at]) || @scheduled.send_at)
    saved = @scheduled.pending? && @scheduled.save
    flash.now[:alert] = @scheduled.errors.full_messages.to_sentence.presence || "That message has already gone." unless saved
    refresh
  end

  def destroy
    @scheduled.cancel!
    refresh
  end

  def send_now
    sent = @scheduled.deliver!(now: true)
    flash.now[:alert] = @scheduled.failure_reason.presence || "That message couldn't be sent." unless sent&.persisted?
    refresh
  end

  private

  delegate :scheduled_when, to: :helpers

  def set_conversation
    @conversation = current_user.conversations.find(params[:conversation_id])
  end

  def set_scheduled_message
    @scheduled = current_user.scheduled_messages.find(params[:id])
    @conversation = @scheduled.conversation
  end

  # "morning": 8 am their time (or yours, if theirs isn't shown to you).
  # Otherwise an ISO time from the picker.
  def chosen_send_at
    return parse_time(params[:send_at]) unless params[:send_at_preset] == "morning"

    zone = helpers.visible_local_zone(@conversation.other_participant_for(current_user)) || current_user.local_zone || Time.zone
    ScheduledMessage.next_morning(zone)
  end

  def parse_time(value)
    Time.iso8601(value.to_s)
  rescue ArgumentError
    nil
  end

  def attachments?
    message = optional_params(:message)
    %i[images documents voice_note].any? { |key| Array(message[key]).compact_blank.any? }
  end

  def reply_with_error(text)
    respond_to do |format|
      format.html { redirect_to conversation_path(@conversation), alert: text }
      format.turbo_stream do
        render turbo_stream: turbo_stream.update_all(".sl-error", text), status: :unprocessable_entity
      end
    end
  end

  # Redraw both places a scheduled message can be seen (Turbo skips the one
  # that isn't on the page).
  def refresh
    respond_to do |format|
      format.html { redirect_back fallback_location: conversations_path, alert: flash.now[:alert] }
      format.turbo_stream { render "scheduled_messages/refresh" }
    end
  end
end
