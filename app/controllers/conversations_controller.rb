# frozen_string_literal: true

class ConversationsController < ApplicationController
  before_action :authenticate_user!
  # Starting chats with one connection after another, fast, is a spam pattern.
  member_rate_limit to: 20, within: 10.minutes, only: :create, name: "conversation-start",
                    message: "You're starting a lot of new chats. Take a breath and try again in a few minutes."
  # The inbox search asks again as the member types (debounced in
  # inbox_search_controller.js): a fast typist is a few requests a second.
  member_rate_limit to: 120, within: 1.minute, only: :filter, name: "inbox-filter",
                    message: "You're searching very fast. Give it a moment and try again."
  before_action :set_conversation, only: [ :show, :archive, :mark_read, :earlier, :newer ]

  def index
    load_index_list
    # Computers show the newest conversation beside the list. Phones and the
    # apps show the list only, so they don't get it: the hidden chat (its
    # messages, composer, emoji picker and live updates) was built on every
    # visit and made the list freeze after coming back from a chat.
    @conversation = @conversations.first if chat_beside_list?
    load_thread if @conversation
    load_status_strip
  end

  # GET /inbox/filter?q=: the inbox search, as the member types. Only the
  # rows change; the box keeps its focus and caret.
  def filter
    load_index_list
    active = @conversations.find { |c| c.id == params[:open].to_i } if params[:open].present?
    respond_to do |format|
      format.turbo_stream do
        render turbo_stream: turbo_stream.update("msg_rows", partial: "conversations/rows",
                                                             locals: { conversations: @conversations, filter: @filter, active: active })
      end
      format.html { redirect_to conversations_path(q: @search.query.presence, filter: (@filter if @filter == "unread")) }
    end
  end

  # "New message": pick one of your connections.
  def new
    @connections = current_user.connections.uniq.sort_by { |u| u.display_name.downcase }
  end

  def show
    drawer = params[:drawer].present?
    load_sidebar unless drawer
    load_thread
    # Turbo prefetches a link when the pointer rests on it; only a real visit
    # counts as reading the chat.
    unless request.headers["X-Sec-Purpose"] == "prefetch"
      @conversation.mark_read_for!(current_user)
      clear_message_notifications
    end
    # Opened from the desktop Messages chip: just the chat, for its drawer.
    render :drawer_chat, layout: false if drawer
  end

  # GET /inbox/drawer: the desktop Messages chip's recent chats.
  DRAWER_ROWS = 8
  def drawer
    @conversations = conversation_scope.reject { |c| c.last_message_at.nil? }.first(DRAWER_ROWS)
    load_list_meta
    render layout: false
  end

  def create
    @recipient = User.find(params[:recipient_id])
    unless current_user.connected_with?(@recipient)
      redirect_back fallback_location: user_path(@recipient.username), alert: "You can only message accepted connections."
      return
    end
    if MessageBlock.between?(current_user, @recipient)
      redirect_back fallback_location: user_path(@recipient.username), alert: "Messaging is blocked between you and #{@recipient.display_name}."
      return
    end

    @conversation = Conversation.find_or_create_between!(current_user, @recipient)
    # A ready-to-send greeting (e.g. "Happy birthday!") can ride along into the composer.
    redirect_to conversation_path(@conversation, draft: params[:draft].presence&.first(500))
  end

  # "Load earlier messages": the previous page, inserted above what's on screen.
  def earlier
    before = @conversation.messages.find(params[:before])
    @older = thread_scope.where(created_at: ...before.created_at).order(created_at: :desc).limit(THREAD_PAGE).to_a.reverse
    @has_earlier = @older.any? && thread_scope.where(created_at: ...@older.first.created_at).exists?
    @seam = thread_scope.find(before.id)
    respond_to do |format|
      format.turbo_stream
      format.html { redirect_to conversation_path(@conversation) }
    end
  end

  # Catch-up for an open chat: anything that arrived after the last message on
  # screen. The live stream can drop on a phone (the app sleeps, the network
  # changes); the chat asks here when it wakes and on a slow timer, so a
  # message never waits for the reader to leave and come back.
  def newer
    after = @conversation.messages.find_by(id: params[:after])
    scope = thread_scope.order(:created_at)
    scope = scope.where("messages.created_at > ? OR (messages.created_at = ? AND messages.id > ?)", after.created_at, after.created_at, after.id) if after
    @newer = scope.limit(THREAD_PAGE).to_a
    @previous = after && thread_scope.find_by(id: after.id)
    respond_to do |format|
      format.turbo_stream
      format.html { redirect_to conversation_path(@conversation) }
    end
  end

  def archive
    @conversation.participant_for(current_user)&.update!(archived_at: Time.current)
    redirect_to conversations_path, notice: "Chat archived. It comes back when there's a new message."
  end

  def search
    @query = params[:q].to_s.strip
    if @query.length >= 2
      conversation_ids = current_user.conversations.pluck(:id)
      messages = Message.visible
                        .where(conversation_id: conversation_ids)
                        .where("body ILIKE ?", "%#{@query}%")
                        .includes(:sender, conversation: :conversation_participants)
                        .order(created_at: :desc)
      @pagy, @results = pagy(messages, items: 25)
    else
      @pagy = nil
      @results = []
    end
  end

  # Also called by an open chat (chat_read_controller) when a message arrives
  # while it is on screen: that message is read, so it must not raise the badge.
  def mark_read
    @conversation.mark_read_for!(current_user)
    clear_message_notifications
    respond_to do |format|
      format.html { redirect_to conversation_path(@conversation) }
      format.json do
        user = User.find(current_user.id) # counts are memoized per instance
        render json: { messages: user.unread_conversations_count, notifications: user.unread_notifications_count }
      end
    end
  end

  private

  # Reading a conversation clears its chat notifications.
  def clear_message_notifications
    current_user.notifications.unread.direct_message
                .where(notifiable_type: "Message", notifiable_id: @conversation.messages.select(:id))
                .update_all(read_at: Time.current)
  end

  def set_conversation
    @conversation = current_user.conversations.find(params[:id])
  end

  # The inbox list: every chat with a message in it, or only the unread ones,
  # narrowed by the search box (?q=).
  def load_index_list
    @filter = params[:filter] == "unread" ? "unread" : "all"
    @conversations = conversation_scope.reject { |c| c.last_message_at.nil? }
    load_list_meta
    @unread_total = @conversations.count { |c| @unread_by_conversation[c.id].to_i.positive? }
    @conversations = @conversations.select { |c| @unread_by_conversation[c.id].to_i.positive? } if @filter == "unread"
    apply_search
  end

  # Chats opened but never written in stay out of the list (except the one you're in).
  def load_sidebar
    @conversations = conversation_scope.reject { |c| c.last_message_at.nil? && c != @conversation }
    load_list_meta
    apply_search
  end

  # A search keeps going as the member opens chats from its results (the rows
  # link on with ?q=), so the list beside the chat stays narrowed.
  def apply_search
    @search = InboxSearch.new(current_user, params[:q])
    @conversations = @search.filter(@conversations)
  end

  # Speed: open with the latest messages; "Load earlier messages" fetches the rest in pages.
  THREAD_PAGE = 50

  # The apps never show the chat beside the list (inbox_split_controller), and
  # phone browsers are narrower than the side-by-side layout.
  def chat_beside_list?
    !hotwire_native_app? && !request.user_agent.to_s.match?(/Mobi|iPhone/)
  end

  def load_thread
    newest = thread_scope.order(created_at: :desc).limit(THREAD_PAGE).to_a
    @messages = newest.reverse
    @has_earlier = @messages.any? && thread_scope.where(created_at: ...@messages.first.created_at).exists?
    @message = Message.new
  end

  def thread_scope
    @conversation.messages.visible.includes({ sender: { profile: { avatar_attachment: :blob } } }, { likes: :user }, { reply_to: :sender },
                                            { images_attachments: :blob }, { voice_note_attachment: :blob }, { documents_attachments: :blob })
  end

  # Latest message and unread count for every row in one go (was 3 queries per row).
  def load_list_meta
    ids = @conversations.map(&:id)
    @latest_by_conversation = Message.visible.where(conversation_id: ids)
                                     .select("DISTINCT ON (messages.conversation_id) messages.*")
                                     .order("messages.conversation_id, messages.created_at DESC")
                                     .preload(:images_attachments, :voice_note_attachment, :documents_attachments)
                                     .index_by(&:conversation_id)
    @unread_by_conversation = Message.visible.where(conversation_id: ids).where.not(sender_id: current_user.id)
                                     .joins("INNER JOIN conversation_participants cp ON cp.conversation_id = messages.conversation_id")
                                     .where(cp: { user_id: current_user.id })
                                     .where("cp.last_read_at IS NULL OR messages.created_at > cp.last_read_at")
                                     .group("messages.conversation_id").count
  end

  def conversation_scope
    # Use a subquery instead of joins + DISTINCT. Postgres rejects
    # SELECT DISTINCT when ORDER BY references a column outside the
    # select list (we order by COALESCE(last_message_at, created_at)).
    active_ids = ConversationParticipant.where(
      user_id: current_user.id, archived_at: nil
    ).select(:conversation_id)

    Conversation.where(id: active_ids)
                .includes(conversation_participants: { user: { profile: { avatar_attachment: :blob } } })
                .recent
  end

  # Statuses sit at the top of the inbox: who has one for this member right now (their own first).
  def load_status_strip
    @status_feed = StatusFeed.new(current_user)
    @status_feed.authors
  rescue StandardError => e
    Rails.logger.warn("[Inbox] status strip skipped: #{e.class}: #{e.message}")
    @status_feed = nil
  end
end
