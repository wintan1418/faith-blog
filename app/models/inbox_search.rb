# frozen_string_literal: true

# Narrows a member's inbox to the chats that match what they typed in the
# search box.
#
# One letter matches the start of the other person's name only (every chat
# has a message with an "a" in it, so text matching would show everything).
# From two letters on it matches anywhere in the name, and the words of any
# message in the chat that the member can still read: deleted messages and
# ones removed by moderation don't count.
#
# It only ever looks inside the conversations it is given, so whose chats are
# shown stays the inbox's decision.
class InboxSearch
  MIN_TEXT_LENGTH = 2
  MAX_LENGTH = 100

  attr_reader :query

  def initialize(viewer, query)
    @viewer = viewer
    @query = query.to_s.squish.first(MAX_LENGTH)
  end

  def active? = query.present?

  # Searching message text as well as names.
  def text? = query.length >= MIN_TEXT_LENGTH

  # conversations: the inbox list, loaded and in order. Keeps that order.
  def filter(conversations)
    return conversations unless active?

    @text_matches = message_matches(conversations)
    conversations.select { |conversation| name_match?(conversation) || @text_matches.key?(conversation.id) }
  end

  # The newest matching message in a chat found by its messages rather than
  # its name: the row shows it, so the member sees why the chat is there.
  def text_match_for(conversation)
    return nil if @text_matches.nil? || name_match?(conversation)

    @text_matches[conversation.id]
  end

  private

  def name_match?(conversation)
    name = conversation.other_participant_for(@viewer)&.display_name.to_s.downcase
    needle = query.downcase
    text? ? name.include?(needle) : name.start_with?(needle)
  end

  def message_matches(conversations)
    return {} unless text? && conversations.any?

    Message.visible.where(conversation_id: conversations.map(&:id), removed_at: nil)
           .where("messages.body ILIKE ?", "%#{Message.sanitize_sql_like(query)}%")
           .select("DISTINCT ON (messages.conversation_id) messages.*")
           .order("messages.conversation_id, messages.created_at DESC")
           .preload(:images_attachments, :voice_note_attachment, :documents_attachments)
           .index_by(&:conversation_id)
  end
end
