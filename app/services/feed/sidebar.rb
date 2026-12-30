# frozen_string_literal: true

module Feed
  # What the feed's side column shows: the prayer room and its open requests,
  # the day's verses and golden breaths, brethren's birthdays and work
  # anniversaries, the reading plan in progress, trending breaths, who to
  # follow, and the latest release and new-member announcements.
  #
  # The community-wide lists are the same for everyone, so they are cached as
  # ids for a few minutes; each viewer then drops what they mustn't see.
  class Sidebar
    # Community-wide sidebar bits are the same for everyone: refresh every few minutes.
    TTL = 5.minutes
    WHO_TO_FOLLOW = 3

    def initialize(viewer)
      @viewer = viewer
    end

    def prayer_room
      Room.where(id: cached_ids(:prayer_room) { Room.prayers.public_rooms.ordered.limit(1).pluck(:id) }).first
    end

    def open_prayer_requests_count
      cached_ids(:open_prayer_count) { prayer_posts.count }
    end

    def open_prayer_requests
      load_by_ids(Post.includes(:user, :room), cached_ids(:open_prayers) { prayer_posts.limit(3).pluck(:id) })
        .reject { |post| hidden?(post) }
    end

    def daily_verses
      load_by_ids(BibleVerse, cached_ids(:daily_verses) { BibleVerse.active.ordered.limit(20).pluck(:id) })
    end

    def daily_breaths
      load_by_ids(GoldenBreath, cached_ids(:daily_breaths) { GoldenBreath.active.ordered.limit(20).pluck(:id) })
    end

    # Each card can be closed; it stays closed for that day (birthdays) or
    # that month (work anniversaries), then the next ones show again.
    def birthdays_key = "birthdays-#{Profile.today_for_birthdays.iso8601}"
    def anniversaries_key = "work-anniv-#{Date.current.strftime('%Y-%m')}"
    def my_anniversary_key = "my-work-anniv-#{Date.current.strftime('%Y-%m')}"

    def birthdays_today(key)
      viewer.card_dismissed?(key) ? [] : viewer.brethren_birthdays_today.to_a
    end

    def work_anniversaries(key)
      viewer.card_dismissed?(key) ? [] : viewer.brethren_work_anniversaries.to_a
    end

    def my_work_anniversary(key)
      viewer.work_anniversary unless viewer.card_dismissed?(key)
    end

    def reading_plan
      viewer.user_reading_plans.where(completed: false).order(updated_at: :desc).first
    end

    def trending_breaths
      trending_ids = cached_ids(:trending) do
        Post.published.where(published_at: 7.days.ago..)
            .order(Arel.sql("(likes_count * 2 + comments_count * 3 + views_count * 0.1) DESC"))
            .limit(4).pluck(:id)
      end
      load_by_ids(Post.includes(:user, :room), trending_ids).reject { |post| hidden?(post) }
    end

    # The most active authors they don't follow yet; if there aren't enough,
    # the newest members, so the widget never disappears.
    def who_to_follow
      following_ids = viewer.following.pluck(:id) << viewer.id
      # Named breaths only: an anonymous one mustn't make its author "active".
      active_author_ids = Post.published.named
                              .where(published_at: 30.days.ago..)
                              .where.not(user_id: following_ids + viewer.blocked_user_ids)
                              .group(:user_id)
                              .order(Arel.sql("COUNT(*) DESC"))
                              .limit(WHO_TO_FOLLOW)
                              .pluck(:user_id)
      people = User.where(id: active_author_ids).includes(:profile).to_a
      return people if people.size >= WHO_TO_FOLLOW

      need = WHO_TO_FOLLOW - people.size
      already_ids = following_ids + people.map(&:id)
      fillers = User.respond_to?(:active) ? User.active : User.all
      fillers = fillers.where.not(id: already_ids).order(created_at: :desc).limit(need).includes(:profile)
      people + fillers.to_a
    end

    def release_announcement
      Announcement.where(id: cached_ids(:release) { Announcement.latest_release&.id }).first
    end

    def new_member_announcements
      load_by_ids(Announcement.includes(:user),
                  cached_ids(:new_members) { Announcement.recent_new_members(limit: 4).pluck(:id) })
    end

    private

    attr_reader :viewer

    def prayer_posts
      Post.published.where(room_id: Room.prayers.select(:id)).recent
    end

    # The sidebar lists are shared by everyone (cached); drop blocked people
    # (never by an anonymous breath's hidden author) and closed rooms per viewer.
    def hidden?(post)
      (!post.anonymous? && viewer.blocked_user_ids.include?(post.user_id)) || !post.room_accessible_by?(viewer)
    end

    # Cached as ids (cheap to reload, safe across deploys) rather than whole records.
    # If the cache store is unavailable (e.g. its table is missing in production),
    # just compute the value: the feed must never fail because of caching.
    def cached_ids(key, &block)
      Rails.cache.fetch([ "feed-sidebar", key ], expires_in: TTL, &block)
    rescue StandardError => e
      Rails.logger.warn("[feed] cache unavailable (#{e.class}: #{e.message}); computing #{key} directly")
      block.call
    end

    def load_by_ids(scope, ids)
      records = scope.where(id: ids).index_by(&:id)
      ids.filter_map { |id| records[id] }
    end
  end
end
