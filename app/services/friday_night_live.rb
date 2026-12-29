# frozen_string_literal: true

# Friday Night Live, every Friday (UTC):
#   18:00  reminder alert to everyone: "starts in 1 hour"
#   19:00  "we're live" alert
#   20:00  results post from the Brethreign page: top 5 tagged by @username,
#          pinned for 24 hours; the top 3 earn seeds.
# The admin picks the activity or skips a week (Admin → Friday Night Live).
# Each step runs once per Friday, even if the job runs twice.
module FridayNightLive
  OPT_OUT_KEY = "no-friday-night-live"
  TAG = "Friday Night Live"
  PRIZES = [ "fnl_first", "fnl_second", "fnl_third" ].freeze
  MEDALS = [ "🥇", "🥈", "🥉", "4.", "5." ].freeze

  module_function

  def tonight(now = Time.current)
    day = now.utc.to_date
    day.friday? ? FridayNight.for(day) : nil
  end

  def audience
    LandingNumbers.members_scope.where(active: true).where.not("? = ANY(users.dismissed_cards)", OPT_OUT_KEY)
  end

  def remind!(now = Time.current)
    night = tonight(now)
    return if night.nil? || night.skipped?

    night.update_columns(reminder_sent_at: now) unless night.reminder_sent_at
    told = Notification.where(notification_type: :friday_night_live, notifiable: night).select(:user_id)
    fan_out(night, audience.where.not(id: told))
  end

  def go_live!(now = Time.current)
    night = tonight(now)
    return if night.nil? || night.skipped?

    night.update_columns(live_sent_at: now) unless night.live_sent_at
    told = Notification.where(notification_type: :friday_night_live, notifiable: night)
                       .where(created_at: night.live_sent_at..).select(:user_id)
    fan_out(night, audience.where.not(id: told))
  end

  def fan_out(night, scope)
    count = 0
    scope.find_each do |user|
      Notification.create(user: user, notifiable: night, notification_type: :friday_night_live)
      count += 1
    end
    count
  end

  # [[user, score], ...] for the hour, best first.
  def standings(night, limit: 5)
    window = night.starts_at...night.ends_at
    counts =
      case night.activity
      when "word_hunt" then WordHuntFind.where(created_at: window).group(:user_id).count
      when "quiz"      then GameAttempt.game_bible_quiz.where(played_at: window).group(:user_id).sum(:score)
      when "toon"
        room = Room.find_by(slug: "toons")
        room ? Comment.joins(:post).where(posts: { room_id: room.id }).where(created_at: window).group(:user_id).count : {}
      when "fellowship" then fellowship_counts(window)
      else {}
      end
    allowed = HousePost.board_user_ids(counts.keys)
    ranked = counts.select { |id, n| allowed.include?(id) && n.to_i.positive? }.sort_by { |id, n| [ -n.to_i, id ] }.first(limit)
    users = User.where(id: ranked.map(&:first)).index_by(&:id)
    ranked.map { |id, n| [ users[id], n.to_i ] }.select(&:first)
  end

  # Passages each member shared with someone in Fellowship during the hour.
  def fellowship_counts(window)
    FellowshipGame.where(finished_at: window).where.not(guest_id: nil).each_with_object(Hash.new(0)) do |game, counts|
      shared = game.shared_rounds.size
      [ game.host_id, game.guest_id ].each { |id| counts[id] += shared }
    end
  end

  def unit(night, n)
    case night.activity
    when "fellowship" then "#{n} #{n == 1 ? 'passage' : 'passages'} shared"
    when "word_hunt" then "#{n} #{n == 1 ? 'word' : 'words'}"
    when "quiz" then "#{n} #{n == 1 ? 'point' : 'points'}"
    else "#{n} #{n == 1 ? 'comment' : 'comments'}"
    end
  end

  def results_html(night, rows)
    h = HousePost.method(:h)
    lines = rows.each_with_index.map { |(user, n), i| "<div>#{MEDALS[i]} @#{h.(user.username)} · #{h.(unit(night, n))}</div>" }.join
    "<div><strong>Friday Night Live results 🏆</strong></div><div><br></div>" \
      "<div>Tonight's #{h.(night.name)}: thank you to everyone who played!</div><div><br></div>#{lines}" \
      "<div><br></div><div>The top 3 earn bonus seeds. See you next Friday, #{h.(night.time_label)} 👋</div>"
  end

  def results!(now = Time.current)
    night = tonight(now)
    return if night.nil? || night.skipped? || night.results_at

    rows = standings(night)
    post = nil
    if rows.any?
      post = HousePost.create!(results_html(night, rows), tag: TAG, featured: true)
      rows.first(3).each_with_index do |(user, _), i|
        Seeds.award(user_id: user.id, kind: PRIZES[i], source: night, at: now)
      end
      FridayNightUnpinJob.set(wait_until: now + 24.hours).perform_later(post.id) if post
    end
    night.update_columns(results_at: now, results_post_id: post&.id)
    post
  end
end
