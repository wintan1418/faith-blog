# frozen_string_literal: true

# Admin → Live Moments: create a live night, run it (end, extend, announce,
# take posts down) and see how it went.
class Admin::LiveEventsController < ApplicationController
  before_action :authenticate_admin!
  before_action :set_event, except: %i[index new create]
  layout "admin"

  def index
    @events = LiveEvent.order(starts_at: :desc)
  end

  def new
    now = LiveEvent::LAGOS.now
    @event = LiveEvent.new(starts_at: now.change(hour: 19), ends_at: (now + 1.day).change(hour: 5))
  end

  def create
    @event = LiveEvent.new(event_params)
    if @event.save
      redirect_to edit_admin_live_event_path(@event), notice: "Live Moment created. Its page: #{live_event_url(@event)}"
    else
      render :new, status: :unprocessable_entity
    end
  end

  def edit
    @results = @event.results
    @updates = @event.live_updates.where(removed: false).includes(:user).order(created_at: :desc).limit(50)
  end

  def update
    if @event.update(event_params)
      redirect_to edit_admin_live_event_path(@event), notice: "Saved."
    else
      edit
      render :edit, status: :unprocessable_entity
    end
  end

  def end_now
    @event.update!(ends_at: Time.current) unless @event.ended?
    redirect_to edit_admin_live_event_path(@event), notice: "Ended. The page now shows the night in moments."
  end

  def extend_hour
    @event.update!(ends_at: [ @event.ends_at, Time.current ].max + 1.hour)
    redirect_to edit_admin_live_event_path(@event), notice: "Extended to #{@event.ends_at_lagos.tr('T', ' ')} Lagos time."
  end

  def announce
    if @event.ended?
      redirect_to edit_admin_live_event_path(@event), alert: "It has ended; no alert sent."
    else
      LiveEventAnnounceJob.perform_later(@event)
      redirect_to edit_admin_live_event_path(@event), notice: "Sending the \"it's live\" alert to every member who hasn't had it."
    end
  end

  def remove_update
    @event.live_updates.find(params[:update_id]).take_down!
    redirect_to edit_admin_live_event_path(@event, anchor: "wall"), notice: "Taken off the wall."
  end

  private

  def set_event
    @event = LiveEvent.find_by!(slug: params[:id])
  end

  def event_params
    params.require(:live_event).permit(:title, :slug, :tagline, :host_note, :starts_at_lagos, :ends_at_lagos, :stream_link)
  end
end
