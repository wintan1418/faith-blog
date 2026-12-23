# frozen_string_literal: true

# Who viewed your profile (the LinkedIn standard): recording a view, the
# stats, and the two alerts.
#
#   Weekly    Mondays at 10am in their own time zone: "12 people viewed your
#             profile this week, 4 from Lagos". Only when it's 3 or more.
#   Notable   someone in your field, or hiring, viewed you: at most one a
#             day, only in waking hours (8am to 9pm local).
# Names show for everyone for now. A viewer whose profile is private, or
# who browses privately, shows as "Someone at <company>", "Someone in
# <field>" or "Someone". No give-to-get rule for now: browsing privately
# doesn't hide who viewed you.
module ProfileViews
  OPT_OUT_KEY = "no-profile-view-alerts"
  WEEKLY_MIN = 3
  WEEKLY_WDAY = 1 # Monday
  WEEKLY_HOUR = 10
  WAKING = (8..21)

  module_function

  # Called from the profile page. Returns the view, or nil when it doesn't count.
  def record!(viewed:, viewer:, guest_key: nil, referer: nil, via: nil, now: Time.current)
    return if viewed.nil?
    return if viewer && (viewer.id == viewed.id || viewer.blocked_user_ids.include?(viewed.id))
    return if viewer.nil? && guest_key.blank?

    attrs = { viewed: viewed, viewed_on: now.to_date, source: source_for(via, referer) }
    if viewer
      attrs.merge!(viewer: viewer, anonymous: anonymous?(viewer), viewer_city: viewer.profile&.city&.name,
                   viewer_field: viewer.profile&.industry.presence, viewer_company: company_of(viewer))
    else
      attrs[:guest_key] = Digest::SHA256.hexdigest(guest_key.to_s)[0, 40]
    end
    view = ProfileView.create!(attrs)
    notable!(view, now) if viewer
    view
  rescue ActiveRecord::RecordNotUnique
    nil # already counted today
  end

  # A private profile, or browsing privately: shown by company or field only.
  def anonymous?(viewer)
    profile = viewer.profile
    profile.nil? || profile.public_profile? == false || profile.browse_privately?
  end

  def company_of(viewer)
    viewer.experiences.find(&:current?)&.organization.presence
  end

  def source_for(via, referer)
    return via if ProfileView::SOURCES.include?(via.to_s)

    path = URI.parse(referer.to_s).path.to_s
    case path
    when %r{\A/search} then "search"
    when %r{\A/(feed|posts|\z)} then "feed"
    when %r{\A/brethren_cards} then "card"
    when %r{\A/(rooms|communities)} then "rooms"
    when %r{\A/u/} then "profile"
    else "other"
    end
  rescue URI::InvalidURIError
    "other"
  end

  # The stats page: totals, the day-by-day chart, who looked, and groupings.
  def stats(user, days:, today: Date.current)
    range = (today - (days - 1))..today
    before = (range.first - days)...range.first
    views = ProfileView.where(viewed: user)
    current = views.where(viewed_on: range)
    by_day = current.group(:viewed_on).count
    {
      days: days,
      total: current.count,
      previous: views.where(viewed_on: before).count,
      chart: range.map { |d| [ d, by_day[d].to_i ] },
      cities: share(current.where.not(viewer_city: nil).group(:viewer_city).count),
      fields: share(current.where.not(viewer_field: nil).group(:viewer_field).count),
      sources: share(current.group(:source).count.transform_keys { |k| ProfileView::SOURCE_LABELS.fetch(k, k) })
    }
  end

  # The groupings only mean something once a few people have looked.
  GROUPS_FROM = 3

  # Top groups as [name, people, percent], biggest first.
  def share(counts, top: 4)
    total = counts.values.sum
    return [] if total.zero?

    counts.sort_by { |_k, v| -v }.first(top).map { |k, v| [ k, v, ((v * 100.0) / total).round ] }
  end

  # Who looked, newest first (blocked people never listed).
  def viewers(user, since:, limit: 50)
    ProfileView.where(viewed: user).since(since).where.not(viewer_id: nil)
               .where.not(viewer_id: user.blocked_user_ids)
               .includes(viewer: [ :experiences, { profile: { avatar_attachment: :blob } } ])
               .order(viewed_on: :desc, created_at: :desc).limit(limit)
  end

  # ── Alerts ─────────────────────────────────────────────────────────────
  def alerts_on?(user) = !user.card_dismissed?(OPT_OUT_KEY)

  # Someone in your field, or hiring, viewed you: one a day, waking hours.
  def notable!(view, now = Time.current)
    owner = view.viewed
    return unless alerts_on?(owner) && notable?(view)
    return unless WAKING.cover?(now.in_time_zone(MemberTimeZone.for(owner)).hour)
    return if owner.notifications.profile_viewed.where(created_at: (now - 20.hours)..).exists?

    Notification.create!(user: owner, actor: (view.anonymous? ? nil : view.viewer), notifiable: view, notification_type: :profile_viewed)
  end

  def notable?(view)
    owner_field = view.viewed.profile&.industry.presence
    same_field = owner_field && view.viewer_field.to_s.casecmp?(owner_field)
    hiring = view.viewer&.profile&.open_to.to_a.include?("hiring")
    same_field || hiring
  end

  # Mondays, 10am their time: last week's count, if 3 or more.
  def run_weekly!(now = Time.current, hourly: true)
    sent = 0
    week = (now.to_date - 7)...now.to_date
    counts = ProfileView.where(viewed_on: week).group(:viewed_id).count.select { |_id, n| n >= WEEKLY_MIN }
    User.active.where(id: counts.keys).includes(profile: :city).find_each do |user|
      next unless alerts_on?(user)

      local = now.in_time_zone(MemberTimeZone.for(user))
      next if hourly && !(local.wday == WEEKLY_WDAY && local.hour == WEEKLY_HOUR)
      next if user.notifications.profile_views_weekly.where(created_at: (now - 6.days)..).exists?

      city, from_city = top_city(user, week)
      digest = ProfileViewWeek.create!(user: user, week_start: week.first, views_count: counts[user.id],
                                       top_city: city, top_city_count: from_city.to_i)
      Notification.create!(user: user, notifiable: digest, notification_type: :profile_views_weekly)
      sent += 1
    rescue StandardError => e
      Rails.logger.warn("[profile views] #{user.id}: #{e.class}: #{e.message}")
    end
    sent
  end

  # The city most of them were in, when it's at least two people.
  def top_city(user, week)
    city, n = ProfileView.where(viewed: user, viewed_on: week).where.not(viewer_city: nil).group(:viewer_city).count.max_by(&:last)
    n.to_i >= 2 ? [ city, n ] : [ nil, 0 ]
  end

  # The owner's widget on their own profile: this week, and the week before.
  def week_summary(user, today = Date.current)
    views = ProfileView.where(viewed: user)
    { this_week: views.where(viewed_on: (today - 6)..today).count,
      last_week: views.where(viewed_on: (today - 13)..(today - 7)).count }
  end

  # Views older than 90 days: keep the count per day, drop who it was.
  def prune!(today = Date.current)
    cutoff = today - ProfileView::KEEP_NAMES
    old = ProfileView.where(viewed_on: ...cutoff)
    old.group(:viewed_id, :viewed_on).count.each do |(viewed_id, day), n|
      ProfileViewTotal.upsert({ viewed_id: viewed_id, viewed_on: day, views_count: n }, unique_by: %i[viewed_id viewed_on])
    end
    old.delete_all
  end

  # For the come-back alert: "2 people viewed your profile".
  def highlight_for(user, since)
    n = ProfileView.where(viewed: user).where(created_at: since..).count
    return if n.zero?

    { "text" => "#{n} #{n == 1 ? 'person' : 'people'} viewed your profile", "path" => "/me/profile-views", "icon" => "views" }
  end
end
