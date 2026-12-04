# frozen_string_literal: true

# Live Moments. Anyone can read along from a shared link (that's how it brings
# people in); members post updates and check in.
class LiveEventsController < ApplicationController
  include FriendlyRateLimits

  before_action :authenticate_user!, except: [ :show, :wall, :cheer, :ping ]
  before_action :set_event
  member_rate_limit to: 12, within: 10.minutes, only: :post_update, name: "live-update",
                    message: "That's a lot of updates at once. Give it a minute, then share the next moment."
  # Cheers are for everyone, guests too (it's how they join in before an account).
  member_rate_limit to: 40, within: 1.minute, only: :cheer, name: "live-cheer", json: true
  member_rate_limit to: 30, within: 1.minute, only: :ping, name: "live-ping", json: true, per: :ip

  def show
    @updates = @event.wall.limit(60)
    @checkin = current_user && @event.live_checkins.find_by(user: current_user)
  end

  # Guests can't hold a live connection, so their wall refreshes itself.
  def wall
    render partial: "live_events/wall", locals: { event: @event, updates: @event.wall.limit(60) }
  end

  def post_update
    return redirect_to(live_event_path(@event), alert: "This moment has ended.") if @event.ended?

    update = @event.live_updates.new(user: current_user, body: params.dig(:live_update, :body),
                                     kind: params.dig(:live_update, :kind).presence || "update")
    if update.save
      respond_to do |format|
        format.turbo_stream { render turbo_stream: turbo_stream.replace("live_composer", partial: "live_events/composer", locals: { event: @event }) }
        format.html { redirect_to live_event_path(@event) }
      end
    else
      redirect_to live_event_path(@event), alert: update.errors.full_messages.to_sentence
    end
  end

  def cheer
    return head(:gone) if @event.ended?

    emoji = LiveEvent::CHEERS.include?(params[:emoji]) ? params[:emoji] : LiveEvent::CHEERS.first
    @event.cheer!(emoji)
    head :no_content
  end

  # Each open page says "still here" every 30 seconds and gets the count back.
  def ping
    token = params[:viewer].to_s
    LiveViewer.seen!(@event, token) if token.match?(/\A[a-z0-9]{16,40}\z/) && !@event.ended?
    render json: { watching: LiveViewer.watching(@event) }
  end

  def checkin
    kind = LiveCheckin::KINDS.include?(params[:kind]) ? params[:kind] : "home"
    record = @event.live_checkins.find_or_initialize_by(user: current_user)
    record.update!(kind: kind)
    respond_to do |format|
      format.turbo_stream do
        render turbo_stream: [
          turbo_stream.replace(helpers.dom_id(@event, :checkin), partial: "live_events/checkin", locals: { event: @event, checkin: record }),
          turbo_stream.replace(helpers.dom_id(@event, :counts), partial: "live_events/counts", locals: { event: @event })
        ]
      end
      format.html { redirect_to live_event_path(@event) }
    end
  rescue ActiveRecord::RecordNotUnique
    redirect_to live_event_path(@event)
  end

  private

  def set_event
    @event = LiveEvent.find_by!(slug: params[:slug])
  end
end
