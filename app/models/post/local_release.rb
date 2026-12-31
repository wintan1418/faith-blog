# frozen_string_literal: true

# A scheduled breath that opens on each member's own clock: from midnight on
# its release_on date wherever they are (the New Year video goes out at New
# Year in Lagos, London and Los Angeles alike). Until then it stays a
# scheduled breath, out of profiles, search and the API. scheduled_for is set
# to when the last time zone reaches that date, and the scheduled publisher
# then publishes it for everyone as usual.
#
# Members whose day has come see it pinned at the top of their feed and can
# open its page; guests and members with no known zone go by the site's zone.
class Post::LocalRelease
  # The last place on earth to reach a date (UTC-12) gets there 12 hours
  # after UTC midnight.
  LAST_ZONE_LAG = 12.hours

  def self.today_for(viewer)
    zone = viewer.respond_to?(:local_zone) ? viewer.local_zone : nil
    Time.current.in_time_zone(zone || Time.zone).to_date
  end

  # Breaths already open for this viewer but not yet published for everyone.
  def self.open_for(viewer)
    Post.where(status: :scheduled).where.not(release_on: nil).where(release_on: ..today_for(viewer))
  end

  # When a breath released locally on `date` should publish for everyone.
  def self.publish_everywhere_at(date) = date.in_time_zone("UTC").beginning_of_day + LAST_ZONE_LAG

  def initialize(post)
    @post = post
  end

  def open_for?(viewer)
    @post.scheduled? && @post.release_on.present? && @post.release_on <= self.class.today_for(viewer)
  end
end
