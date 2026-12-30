# frozen_string_literal: true

# One chat notification per conversation: "Maria: See you at 7", or
# "Maria sent you 3 messages" when several are waiting.
class Notification::Kinds::DirectMessages < Notification::Kind
  kind :direct_message, icon: "mail", path: -> { routes.conversation_path(notifiable.conversation) } do
    conversation = notifiable.try(:conversation)
    waiting = conversation ? conversation.unread_count_for(user) : 1
    preview = notifiable.try(:body).to_s.squish

    if waiting > 1
      "#{actor_name} sent you #{waiting} messages"
    elsif preview.present? && preview != "[deleted]"
      "#{actor_name}: #{preview.truncate(120)}"
    elsif notifiable.try(:has_gif?) && !notifiable.try(:deleted?)
      "#{actor_name} sent you a GIF"
    else
      "#{actor_name} sent you a message"
    end
  end
end
