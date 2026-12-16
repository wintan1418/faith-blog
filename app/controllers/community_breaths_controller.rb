# frozen_string_literal: true

# Posts in a community's stream: writing, editing, removing, pinning, saving
# and voting in a post's poll. Members only, and only in channels they see.
class CommunityBreathsController < ApplicationController
  include CommunityScope

  before_action :authenticate_user!
  before_action :set_community_and_require_membership!
  before_action :set_breath, except: :create

  # One post, drawn for the person asking. The live stream fetches this when
  # it hears a post changed. 204 when the post is not part of what they are
  # looking at (another channel, or a channel while they read General); 404
  # when it is gone or not theirs to see.
  def show
    load_stream_context
    return head :no_content if @channel && @breath.channel_id != @channel.id
    return head :no_content if params[:general].present? && @breath.channel_id

    @breath = with_post_parts(visible_breaths).find(@breath.id)
    @membership.mark_read!(@channel) if params[:seen].present? && @membership.last_read_at
    render partial: "communities/post", locals: { breath: @breath, fresh: false }
  end

  def create
    channel = @community.visible_channels(current_user).find_by(slug: nested_param(:community_breath, :channel).to_s)
    if channel && !channel.can_post?(@membership)
      message = "Only the owner, admins and moderators post in ##{channel.name}. You can still reply."
      return refuse_live(message, :forbidden) if live_send?

      return redirect_to community_path(@community, channel: channel.slug), alert: message
    end

    breath = @community.breaths.build(user: current_user, body: nested_param(:community_breath, :body).to_s, channel: channel)
    attach(breath.images, :images)
    attach(breath.files, :files)
    build_poll(breath)
    if breath.save
      # From the message box: straight into the open channel, no reload.
      if live_send?
        load_stream_context
        @channel = channel
        render turbo_stream: turbo_stream.append("cw-posts", partial: "communities/post", locals: { breath: with_post_parts(@community.breaths).find(breath.id) })
      else
        redirect_to community_path(@community, channel: channel&.slug), notice: "Posted."
      end
    elsif live_send?
      refuse_live(breath.errors.full_messages.to_sentence, :unprocessable_content)
    else
      redirect_to community_path(@community, channel: channel&.slug), alert: breath.errors.full_messages.to_sentence
    end
  end

  # Only the writer corrects their own words.
  def update
    return redirect_to(back, alert: "You can only edit your own posts.") unless @breath.user_id == current_user.id

    if @breath.update(body: nested_param(:community_breath, :body).to_s, edited_at: Time.current)
      redirect_to back, notice: "Post updated."
    else
      redirect_to back, alert: @breath.errors.full_messages.to_sentence
    end
  end

  def destroy
    return redirect_to(back, alert: "You can only remove your own posts.") unless @breath.user_id == current_user.id || community_staff?

    @breath.destroy
    redirect_to community_path(@community, channel: params[:channel].presence), notice: "Post removed."
  end

  def pin
    set_pin(Time.current, "Pinned to the top.")
  end

  def unpin
    set_pin(nil, "Unpinned.")
  end

  # Keep a post to come back to, or let it go.
  def save
    CommunitySave.toggle!(@breath, current_user)
    respond_to do |format|
      format.turbo_stream do
        render turbo_stream: turbo_stream.replace(helpers.dom_id(@breath, :save), partial: "communities/save_button",
                                                                                  locals: { breath: @breath.reload })
      end
      format.html { redirect_to back }
    end
  end

  # Pick an option in the post's poll (again to take it back).
  def vote
    poll = @breath.poll or return head(:not_found)
    poll.vote!(current_user, poll.options.find(params[:option]))
    respond_to do |format|
      format.turbo_stream do
        render turbo_stream: turbo_stream.replace(helpers.dom_id(@breath, :poll), partial: "communities/poll",
                                                                                  locals: { breath: @breath, poll: CommunityPoll.includes(:options, :votes).find(poll.id) })
      end
      format.html { redirect_to back }
    end
  rescue ActiveRecord::RecordInvalid
    redirect_to back, alert: "This poll is closed."
  end

  # A leader marks a message as one nobody should miss, or takes that back.
  def must_read
    return redirect_to(back, alert: "Only the owner, an admin or a moderator can mark a must-read.") unless community_staff?

    @breath.must_read!(by: current_user)
    @community.announce_change(@breath.id, "edit")
    redirect_to back, notice: "Marked must-read. It stays at the top for each person until they tap Seen."
  end

  def not_must_read
    return redirect_to(back, alert: "Only the owner, an admin or a moderator can change that.") unless community_staff?

    @breath.update_columns(must_read_at: nil)
    @breath.acks.delete_all
    @community.announce_change(@breath.id, "edit")
    redirect_to back, notice: "No longer a must-read."
  end

  # "Seen": this person has read the must-read.
  def ack
    CommunityAck.create_or_find_by!(community_breath_id: @breath.id, user_id: current_user.id) { |ack| ack.created_at = Time.current } if @breath.must_read?
    respond_to do |format|
      format.turbo_stream { render turbo_stream: turbo_stream.remove("must-read-#{@breath.id}") }
      format.html { redirect_to back }
    end
  end

  # The writer or a leader stops the voting.
  def close_poll
    poll = @breath.poll or return head(:not_found)
    return redirect_to(back, alert: "Only the person who asked can close this poll.") unless @breath.user_id == current_user.id || community_staff?

    poll.update!(closes_at: Time.current)
    @community.announce_change(@breath.id, "edit")
    redirect_to back, notice: "Poll closed."
  end

  private

  # Sent from the message box without leaving the page.
  def live_send? = params[:live].present? && request.headers["Accept"].to_s.include?("turbo-stream")

  # A message that can't go: say why under the box, and leave the page (and
  # the words, which the box puts back) where they are. A redirect here would
  # reload the whole channel.
  def refuse_live(message, status)
    render turbo_stream: turbo_stream.update("cm-compose-error", message), status: status
  end

  def set_breath
    @breath = visible_breaths.find(params[:id])
  end

  def back = community_path(@community, channel: params[:channel].presence, anchor: "cw-post-#{@breath.id}")

  def set_pin(at, notice)
    return redirect_to(back, alert: "Only the owner, an admin or a moderator can pin posts.") unless community_staff?

    @breath.update_columns(pinned_at: at)
    @community.announce_change(@breath.id, "edit")
    redirect_to community_path(@community, channel: params[:channel].presence), notice: notice
  end

  def attach(attachments, key)
    uploads = Array(nested_param(:community_breath, key)).select { |file| file.respond_to?(:content_type) }
    attachments.attach(uploads) if uploads.any?
  end

  # A poll is added when the editor sends at least one option.
  def build_poll(breath)
    options = Array(nested_param(:community_breath, :poll_options)).map { |text| text.to_s.strip }.reject(&:blank?)
    return if options.empty?

    poll = breath.build_poll
    options.first(CommunityPoll::MAX_OPTIONS + 1).each_with_index { |text, i| poll.options.build(text: text.first(80), position: i) }
  end
end
