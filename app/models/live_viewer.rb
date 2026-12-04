# frozen_string_literal: true

# One open live page (a browser tab), seen within the last minute or so.
# Each tab pings every 30 seconds; the count is the tabs seen recently.
class LiveViewer < ApplicationRecord
  WINDOW = 75.seconds

  belongs_to :live_event

  def self.seen!(event, token)
    upsert({ live_event_id: event.id, token: token, seen_at: Time.current }, unique_by: %i[live_event_id token])
    where(live_event: event, seen_at: ...10.minutes.ago).delete_all if rand < 0.05
  end

  def self.watching(event) = where(live_event: event, seen_at: WINDOW.ago..).count
end
