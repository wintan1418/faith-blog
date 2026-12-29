# frozen_string_literal: true

# 21 Days Together: one small thing a day, 1 to 21 January 2027 (Lagos date).
# The days live in config/together.yml. Most tick themselves off from what
# the member actually did (CHECKS); a few only they can tell us about, so
# they get a Done button. Missed days can still be done later: anything done
# from that day's date onwards counts.
#
# Admins can see any day before it opens with ?preview=N on /together; the
# preview treats today as that day, so checks look at what they did today.
module Together
  TAG = "#21DaysTogether"
  DAYS = 21
  YEAR = 2027
  START = Date.new(YEAR, 1, 1)
  LAST = START + (DAYS - 1)
  OPT_OUT_KEY = "no-together-alerts"
  REPLY_MIN_WORDS = 4

  # The three weeks of the page's doors.
  WEEKS = [ "Show up", "Step out", "Lift others" ].freeze
  # Days whose check counts towards a number, for the page's "2 of 5".
  GOALS = { "five_people" => 5 }.freeze

  Day = Data.define(:number, :title, :why, :kind, :button, :path_key, :check, :manual, :share, :done_lines) do
    def faith? = kind == "faith"
    def goal = GOALS[check]
    def manual? = manual || check == "manual"
    def auto? = check != "manual"
    def date = START + (number - 1)
  end

  module_function

  def days
    @days ||= YAML.load_file(Rails.root.join("config/together.yml")).each_with_index.map do |d, i|
      Day.new(number: i + 1, title: d.fetch("title"), why: d.fetch("why"), kind: d.fetch("kind"),
              button: d.fetch("button"), path_key: d.fetch("path"), check: d.fetch("check"),
              manual: d["manual"] == true, share: d.fetch("share"), done_lines: Array(d["done"]).freeze)
    end.freeze
  end

  def day(number)
    days[number.to_i - 1] if number.to_i.between?(1, DAYS)
  end

  def today = LagosDay.today

  # Today's day of the campaign (1-21), 0 outside it.
  def day_today(date = today) = date.between?(START, LAST) ? (date - START).to_i + 1 : 0

  def live?(date = today) = day_today(date).positive?

  # Shown after it ends too (the page stays up), but only "live" days alert.
  def over?(date = today) = date > LAST

  # The last day a member can open: today while it runs, all 21 after.
  def open_through(date = today)
    return DAYS if over?(date)

    day_today(date)
  end

  def done_days(user)
    return [] unless user

    TogetherDay.where(user: user, year: YEAR).order(:day).pluck(:day)
  end

  # Days in a row up to today (or up to yesterday, while today is still open).
  def streak(days_done, today_day)
    set = days_done.to_set
    start = set.include?(today_day) ? today_day : today_day - 1
    count = 0
    start.downto(1) { |d| set.include?(d) ? count += 1 : break }
    count
  end

  def people_in = TogetherDay.where(year: YEAR).distinct.count(:user_id)

  def people_done(day_number) = TogetherDay.where(year: YEAR, day: day_number).count

  def week_label(week) = "Week #{week} · #{WEEKS[week - 1]}"

  def days_to_go(date = today) = (START - date).to_i

  # How far a member is with a day that counts towards a number (Day 3's
  # five people): { count:, goal:, people: } with the people they added, or
  # nil for days that are simply done or not.
  def progress(user, day, preview: false)
    return unless user && day&.goal

    since = (preview ? today : day.date).in_time_zone(LagosDay::ZONE).beginning_of_day
    ids = Follow.where(follower_id: user.id, created_at: since..).order(:created_at).pluck(:following_id) +
          ConnectionRequest.where(sender_id: user.id, created_at: since..).order(:created_at).pluck(:receiver_id)
    count = ids.size
    people = User.where(id: ids.uniq.first(day.goal)).includes(profile: { avatar_attachment: :blob }).index_by(&:id)
    { count: count, goal: day.goal, people: ids.uniq.first(day.goal).filter_map { |id| people[id] } }
  end

  # ── Ticking days off ────────────────────────────────────────────────

  # Looks for each open, unfinished day the member could have done and marks
  # the ones they did. `upto` is the last day to look at; `preview` makes the
  # checks look at today instead of the day's own date (admins, before 1 Jan).
  def sync!(user, upto:, preview: false)
    return [] unless user && upto.to_i.positive?

    done = done_days(user).to_set
    newly = days.first(upto).reject { |d| done.include?(d.number) || !d.auto? }.select do |d|
      since = preview ? today : d.date
      passed?(user, d, since.in_time_zone(LagosDay::ZONE).beginning_of_day)
    end
    newly.each { |d| mark!(user, d.number, how: "auto") }
    UserBadge.check!(user) if newly.any?
    newly.map(&:number)
  end

  # For the feed's chip: is today's day done? Ticks it off first if the
  # member has done it since (one cheap check, only while it's still open).
  def today_done!(user, number = day_today)
    return false unless user && number.to_i.positive?
    return true if TogetherDay.exists?(user: user, year: YEAR, day: number)

    d = day(number)
    return false unless d&.auto? && passed?(user, d, d.date.in_time_zone(LagosDay::ZONE).beginning_of_day)

    mark!(user, number, how: "auto")
    UserBadge.check!(user)
    true
  end

  def mark!(user, number, how:)
    TogetherDay.create!(user: user, year: YEAR, day: number, how: how, done_at: Time.current)
  rescue ActiveRecord::RecordNotUnique, ActiveRecord::RecordInvalid
    nil # already done, which is all we wanted
  end

  def passed?(user, day, since)
    check = CHECKS[day.check]
    check ? check.call(user, since) : false
  end

  def breaths(user, since) = user.posts.published.where(anonymous: false, published_at: since..)

  def photo?(user) = user.profile&.avatar&.attached? || false

  # Day 2 asks for two things: a profile photo, then an introduction. The
  # parts and whether each is done, for the day's card; nil for other days.
  def steps(user, day, preview: false)
    return unless user && day&.check == "photo_and_intro"

    since = (preview ? today : day.date).in_time_zone(LagosDay::ZONE).beginning_of_day
    [ { label: "Profile photo", done: photo?(user) },
      { label: "Introduction", done: tagged(breaths(user, since)).exists? } ]
  end

  # The main button's words: Day 2 starts with the photo if there isn't one.
  def button_for(day, user: nil)
    day.path_key == "photo_then_intro" && user && !photo?(user) ? "Add your photo" : day.button
  end

  def tagged(scope)
    scope.joins(:rich_text_content).where("action_text_rich_texts.body ILIKE ?", "%#{TAG}%")
  end

  CHECKS = {
    "breath" => ->(u, since) { breaths(u, since).exists? },
    "tagged_breath" => ->(u, since) { tagged(breaths(u, since)).exists? },
    "photo_and_intro" => ->(u, since) { photo?(u) && tagged(breaths(u, since)).exists? },
    "five_people" => lambda { |u, since|
      Follow.where(follower_id: u.id, created_at: since..).count +
        ConnectionRequest.where(sender_id: u.id, created_at: since..).count >= 5
    },
    "reply" => lambda { |u, since|
      Comment.where(user_id: u.id, deleted_at: nil, created_at: since..).joins(:rich_text_content)
             .where("array_length(regexp_split_to_array(trim(regexp_replace(action_text_rich_texts.body, '<[^>]*>', ' ', 'g')), '\\s+'), 1) >= ?",
                    REPLY_MIN_WORDS).exists?
    },
    "reshare" => lambda { |u, since|
      Reshare.where(user_id: u.id, created_at: since..).exists? ||
        breaths(u, since).where.not(quoted_post_id: nil).exists?
    },
    "profile" => ->(u, _since) { u.profile.present? && u.profile.headline.present? && u.profile.skills.size >= 3 },
    "intercession" => ->(u, since) { PrayerIntercession.where(user_id: u.id, created_at: since..).exists? },
    "friday_night" => lambda { |u, since|
      GameAttempt.where(user_id: u.id, played_at: since..).exists? ||
        WordHuntFind.where(user_id: u.id, created_at: since..).exists?
    },
    "room" => ->(u, since) { RoomMembership.where(user_id: u.id, created_at: since..).exists? },
    "bible" => ->(u, since) { BibleReadingDay.where(user_id: u.id, read_on: since.to_date..).exists? },
    "win_status" => ->(u, since) { Status.where(user_id: u.id, card: "win", removed_at: nil, created_at: since..).exists? },
    "invite" => ->(u, since) { User.where(invited_by_id: u.id, created_at: since..).exists? },
    "first_reply" => lambda { |u, since|
      Comment.where(user_id: u.id, deleted_at: nil, created_at: since..)
             .joins(:post).where.not(posts: { user_id: u.id })
             .where("NOT EXISTS (SELECT 1 FROM comments earlier WHERE earlier.post_id = comments.post_id " \
                    "AND earlier.id < comments.id AND earlier.user_id <> comments.user_id)").exists?
    },
    "endorsement" => ->(u, since) { SkillEndorsement.where(endorser_id: u.id, created_at: since..).exists? },
    "reading_plan" => ->(u, since) { UserReadingPlan.where(user_id: u.id, created_at: since..).exists? },
    "page" => lambda { |u, since|
      PageFollow.where(user_id: u.id, created_at: since..).exists? ||
        Page.where(created_by_id: u.id, created_at: since..).exists?
    },
    "community" => ->(u, since) { CommunityMembership.where(user_id: u.id, created_at: since..).exists? },
    "mention" => lambda { |u, since|
      Mention.where(mentioned_by_type: "User", mentioned_by_id: u.id, mentionable_type: "Post", created_at: since..)
             .where.not(user_id: u.id).exists?
    }
  }.freeze

  # ── Where each day's button goes ───────────────────────────────────

  def path_for(day, user: nil)
    r = Rails.application.routes.url_helpers
    case day.path_key
    when "composer" then r.new_post_path
    when "composer_tagged" then r.new_post_path(prefill: "#{TAG} ")
    when "photo_then_intro"
      user && !photo?(user) ? r.edit_settings_profile_path(anchor: "avatar") : r.new_post_path(prefill: "#{TAG} ")
    when "prayer_requests"
      room = Room.prayers.public_rooms.ordered.first
      room ? r.room_path(room) : r.rooms_path
    when "friday_night" then r.games_path
    when "my_brethren_card" then user ? r.brethren_card_path(user.username) : r.new_user_session_path
    when "new_win_status" then r.new_status_path(card: "win")
    else r.public_send(day.path_key)
    end
  end

  # ── The share card and its text ─────────────────────────────────────

  # The gold line on the picture card: the day's share line without its
  # closing "Join me", which the card already says in big letters.
  def card_line(day)
    parts = day.share.split(/(?<=[.?!])\s+/)
    kept = parts.reject { |part| part.start_with?("Join me") }
    (kept.presence || parts).join(" ")
  end

  def share_text(day, link)
    "Day #{day.number} of #{TAG}: #{day.share}\n\n#{link}"
  end

  # ── Morning post and alerts ─────────────────────────────────────────

  def audience
    LandingNumbers.members_scope.where(active: true).where.not("? = ANY(users.dismissed_cards)", OPT_OUT_KEY)
  end

  def post_title(day) = "21 Days Together · Day #{day.number}: #{day.title}"

  # 6am Lagos: the Brethreign page posts the day and everyone hears about it.
  # Runs once a day; a second run finds the post and the alerts already there.
  # Admin previews before launch write real rows. On Day 1 they go, with any
  # badge they earned, so everyone starts the 21 days from zero.
  def clear_previews!
    opens = START.in_time_zone(LagosDay::ZONE).beginning_of_day
    TogetherDay.where(year: YEAR).where("done_at < ?", opens).delete_all
    UserBadge.where(slug: %w[together_7 together_21]).where("awarded_at < ?", opens).delete_all
  end

  def morning!(date = today)
    day = day(day_today(date))
    return unless day

    clear_previews! if day.number == 1

    official = HousePost.page
    return unless official

    post = Post.find_by(page: official, title: post_title(day)) ||
           HousePost.create!(post_html(day), tag: "21 Days Together", title: post_title(day))
    fan_out(post, :together_day, audience)
    post
  end

  # 6pm Lagos: a nudge to members who have taken part but haven't done today.
  def evening!(date = today)
    day = day(day_today(date))
    return unless day

    post = Post.find_by(page: HousePost.page, title: post_title(day))
    return unless post

    joined = TogetherDay.where(year: YEAR).select(:user_id)
    done_today = TogetherDay.where(year: YEAR, day: day.number).select(:user_id)
    fan_out(post, :together_nudge, audience.where(id: joined).where.not(id: done_today))
  end

  def fan_out(post, type, scope)
    told = Notification.where(notification_type: type, notifiable: post).select(:user_id)
    count = 0
    scope.where.not(id: told).find_each do |user|
      Notification.create(user: user, notifiable: post, notification_type: type)
      count += 1
    end
    count
  end

  def day_for_post(post) = days.find { |d| post_title(d) == post.try(:title) }

  def alert_text(post, nudge:, emoji: true)
    day = day_for_post(post)
    return "21 Days Together on Brethreign" unless day

    text = if nudge
      count = people_done(day.number)
      "Day #{day.number} is still open: #{day.title}.#{" #{count} people have done it today." if count >= 3}"
    else
      "Day #{day.number} of 21 Days Together: #{day.title}"
    end
    emoji ? "#{nudge ? '💬' : '🤝'} #{text}" : text
  end

  def post_html(day)
    h = HousePost.method(:h)
    "<div><strong>Day #{day.number} of 21 Days Together</strong></div><div><br></div>" \
      "<div><strong>#{h.(day.title)}</strong></div><div>#{h.(day.why)}</div><div><br></div>" \
      "<div>Do it today, then share your card. Every day so far is at " \
      "<a href=\"https://brethreign.com/together\">brethreign.com/together</a>. #{h.(TAG)}</div>"
  end
end
