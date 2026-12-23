# frozen_string_literal: true

# People near you: a gentle alert when someone you'd want to meet joins in
# your city, so connections start early.
#
#   Just joined  a new member in your city (joined in the last two days) who
#                chose to be found nearby. At most one a day. The best match
#                first: mutual brethren, then the same work or skills.
#   Roundup      Sundays: "5 people near you joined this week", when two or
#                more joined that you weren't already told about.
# Never more than three a week, never the same person twice, nothing when
# there's no real match. Same city only (the founder's call).
#
# Privacy follows Breathers around you: only people who turned on "Show me
# to breathers near me" and show their city to everyone ever appear; minors
# never appear or get these; blocks both ways, connections, pending requests
# and dismissed suggestions are left out. Runs hourly; each member gets it at
# noon in their own time zone.
module PeopleNearYou
  OPT_OUT_KEY = "no-people-near-you"
  JOINED_WITHIN = 48.hours
  PER_WEEK = 3
  LOCAL_HOUR = 12
  ROUNDUP_WDAY = 0 # Sunday
  ROUNDUP_MIN = 2

  module_function

  # Members who joined recently and can be shown nearby.
  def joiners(since, now = Time.current)
    findable(Profile.joins(:user).where(users: { created_at: since..now }))
  end

  def findable(profiles)
    profiles.where(show_in_nearby: true, city_visibility: :everyone).where.not(city_id: nil)
            .adults_or_unknown.merge(User.active)
  end

  # Who in that city could hear about them.
  def recipients_in(city_ids)
    User.active.joins(:profile).merge(Profile.adults_or_unknown)
        .where(profiles: { city_id: city_ids })
        .where.not("? = ANY(users.dismissed_cards)", OPT_OUT_KEY)
        .includes(profile: :city)
  end

  def run!(now = Time.current, hourly: true)
    sent = 0
    recent = joiners(now - JOINED_WITHIN, now).pluck(:user_id, :city_id)
    weekly = joiners(now - 7.days, now).pluck(:user_id, :city_id)
    city_ids = (recent + weekly).map(&:last).uniq
    return 0 if city_ids.empty?

    recipients_in(city_ids).find_each do |user|
      next if hourly && !due_now?(user, now)
      next if capped?(user, now)

      sent += 1 if just_joined!(user, recent, now) || roundup!(user, weekly, now)
    rescue StandardError => e
      Rails.logger.warn("[people near you] #{user.id}: #{e.class}: #{e.message}")
    end
    Rails.logger.info("[people near you] #{now.utc.strftime('%F %H:00')}: #{sent} sent")
    sent
  end

  def due_now?(user, now = Time.current)
    now.in_time_zone(MemberTimeZone.for(user)).hour == LOCAL_HOUR
  end

  def capped?(user, now = Time.current)
    alerts = NearbyAlert.where(user: user)
    alerts.where(created_at: (now - 20.hours)..).exists? || alerts.where(created_at: (now - 7.days)..).count >= PER_WEEK
  end

  # Ids of people this member shouldn't hear about.
  def excluded_ids(user)
    pending = ConnectionRequest.pending
    ([ user.id ] + user.connection_ids + user.blocked_user_ids +
      pending.where(sender_id: user.id).pluck(:receiver_id) + pending.where(receiver_id: user.id).pluck(:sender_id) +
      user.suggestion_dismissals.pluck(:dismissed_user_id) +
      NearbyAlert.where(user: user).where.not(subject_id: nil).pluck(:subject_id)).to_set
  end

  def just_joined!(user, recent, now)
    city_id = user.profile&.city_id
    skip = excluded_ids(user)
    ids = recent.select { |_id, c| c == city_id }.map(&:first).reject { |id| skip.include?(id) }
    return if ids.empty?

    best = best_match(user, User.where(id: ids).includes(:experiences, :profile).to_a)
    mutuals = (best.connection_ids & user.connection_ids).size
    alert = NearbyAlert.create!(user: user, subject: best, kind: "joined", city_name: user.profile.city&.name,
                                mutuals_count: mutuals)
    Notification.create!(user: user, actor: best, notifiable: alert, notification_type: :people_near_you)
    alert
  rescue ActiveRecord::RecordNotUnique
    nil
  end

  # Mutual brethren first, then the same work, then shared skills.
  def best_match(user, people)
    mine = user.connection_ids.to_set
    my_titles = user.experiences.filter_map(&:title_key).to_set
    my_orgs = user.experiences.filter_map(&:organization_key).to_set
    my_skills = user.profile&.skills.to_a.map(&:downcase).to_set
    people.max_by do |p|
      score = (p.connection_ids.count { |id| mine.include?(id) } * 10)
      score += 5 if p.experiences.any? { |e| my_titles.include?(e.title_key) || my_orgs.include?(e.organization_key) }
      score += p.profile&.skills.to_a.count { |s| my_skills.include?(s.downcase) }
      [ score, p.created_at ]
    end
  end

  def roundup!(user, weekly, now)
    local = now.in_time_zone(MemberTimeZone.for(user))
    return unless local.wday == ROUNDUP_WDAY
    return if NearbyAlert.where(user: user, kind: "roundup", created_at: (now - 6.days)..).exists?

    city_id = user.profile&.city_id
    skip = excluded_ids(user)
    ids = weekly.select { |_id, c| c == city_id }.map(&:first).reject { |id| skip.include?(id) }
    return if ids.size < ROUNDUP_MIN

    alert = NearbyAlert.create!(user: user, kind: "roundup", people_count: ids.size,
                                city_name: user.profile.city&.name, field: same_field_line(user, ids))
    Notification.create!(user: user, notifiable: alert, notification_type: :people_near_you)
    alert
  end

  # "2 who work in tech": joiners in the member's own industry.
  def same_field_line(user, ids)
    industry = user.profile&.industry.presence
    return unless industry

    n = Profile.where(user_id: ids, industry: industry).count
    "#{n} who #{n == 1 ? 'works' : 'work'} in #{industry.downcase}" if n.positive?
  end
end
