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
    respond_to do |format|
      format.turbo_stream do
        render turbo_stream: turbo_stream.replace(helpers.dom_id(event), partial: "communities/event",
                                                                         locals: { event: CommunityEvent.includes(rsvps: :user).find(event.id) })
      end
      format.html { redirect_to community_path(@community, tab: "events") }
    end
  end

  private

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
