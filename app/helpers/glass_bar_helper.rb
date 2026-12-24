# frozen_string_literal: true

# Data for the phone bottom bar's row above the glass (shared/_navbar,
# glass_bar_controller.js).
module GlassBarHelper
  # The Live Moment happening right now, if any: { title:, url:, slug:, sub: }.
  # With no Live Moment, a Room that's live: "Join live: Friday Prayer".
  # Looked up once a minute, not on every page. It's on every page, so it
  # never breaks one: with the cache down it looks it up directly, and if
  # that fails too the row simply stays empty.
  def glass_bar_live_event
    Rails.cache.fetch("glass-bar:live-event", expires_in: 1.minute) { find_glass_bar_live_event }
  rescue StandardError => e
    Rails.logger.warn("[glass-bar] cache unavailable (#{e.class}: #{e.message}); looking up the live moment directly")
    begin
      find_glass_bar_live_event
    rescue StandardError
      nil
    end
  end

  private

  def find_glass_bar_live_event
    event = LiveEvent.showing.find(&:live?)
    return { title: event.title, url: live_event_path(event), slug: event.slug } if event

    room = RoomLiveSession.now.first
    room && { title: "Join live: #{room.room_name}", url: room_path(room.room_slug), slug: "room-live-#{room.id}", sub: room.title }
  end
end
