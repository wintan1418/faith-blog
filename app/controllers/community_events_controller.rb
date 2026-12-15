# frozen_string_literal: true

# A community's calendar. Any member can add an event and say whether they
# are coming; the person who added it, or the owner, an admin or a
# moderator, can remove it.
class CommunityEventsController < ApplicationController
  include CommunityScope

  before_action :authenticate_user!
  before_action :set_community_and_require_membership!

  def create
    event = @community.events.build(user: current_user, title: field(:title), location: field(:location), details: field(:details),
                                    starts_at: moment(:starts_at), ends_at: moment(:ends_at))
    nested_param(:community_event, :slots).to_s.lines.map(&:strip).reject(&:blank?).first(CommunityEventSlot::MAX).each_with_index do |label, i|
      event.slots.build(label: label.first(80), position: i)
    end
    if event.save
      event.answer!(current_user, :going)
      redirect_to community_path(@community, tab: "events"), notice: "Added to the calendar."
    else
      redirect_to community_path(@community, tab: "events"), alert: event.errors.full_messages.to_sentence
    end
  end

  def destroy
    event = @community.events.find(params[:id])
    unless event.user_id == current_user.id || community_staff?
      return redirect_to community_path(@community, tab: "events"), alert: "You can only remove events you added."
    end

    event.destroy
    redirect_to community_path(@community, tab: "events"), notice: "Event removed."
  end

  def rsvp
    event = @community.events.find(params[:id])
    answer = params[:answer].to_s.presence_in(CommunityEventRsvp.answers.keys) or return head(:unprocessable_entity)
    event.answer!(current_user, answer)
    redraw(event)
  end

  # On the day: a leader, or whoever added the event, ticks people present.
  def checkin
    event = @community.events.find(params[:id])
    unless (event.user_id == current_user.id || community_staff?) && event.check_in_open?
      return redirect_to community_path(@community, tab: "events"), alert: "Check-in opens three hours before the event, for the person who added it and for leaders."
    end

    event.check_in!(@community.members.find(params[:user_id]))
    redraw(event)
  end

  # Take a line of the sign-up list, or give it back (a leader can free anyone's).
  def claim
    event = @community.events.find(params[:id])
    slot = event.slots.find(params[:slot_id])
    if slot.user_id.nil?
      slot.update!(user: current_user)
    elsif slot.user_id == current_user.id || community_staff?
      slot.update!(user: nil)
    end
    redraw(event)
  end

  private

  def redraw(event)
    respond_to do |format|
      format.turbo_stream do
        render turbo_stream: turbo_stream.replace(helpers.dom_id(event), partial: "communities/event",
                                                                         locals: { event: CommunityEvent.includes(:slots, rsvps: :user).find(event.id) })
      end
      format.html { redirect_to community_path(@community, tab: "events", anchor: helpers.dom_id(event)) }
    end
  end

  def field(key) = nested_param(:community_event, key).to_s.strip.presence

  # The form sends the moment in UTC (filled in by the page from the
  # person's own clock); without that, the plain field is read as UTC.
  def moment(key)
    value = nested_param(:community_event, "#{key}_utc").presence || nested_param(:community_event, key).presence
    value && Time.find_zone("UTC").parse(value.to_s)
  rescue ArgumentError
    nil
  end
end
