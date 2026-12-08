# frozen_string_literal: true

# "Today's leaders 🏆": once a day (6pm UTC · 7pm Lagos · 6pm London, except
# Fridays, when Friday Night Live has its own results) the Brethreign page
# posts the day's top Word Hunt finders, game scorers and seed earners,
# tagging them by @username so they're called out. Nothing is posted on a day
# with no activity, and there's no alert to everyone: only the winners hear.
module DailyBoard
  TAG = "Today's leaders"
  FIRST_DAY = Date.new(2026, 12, 9)
  TOP = 3

  module_function

  def window(now = Time.current)
    lagos = now.in_time_zone("Africa/Lagos")
    lagos.beginning_of_day..now
  end

  def top(counts)
    allowed = HousePost.board_user_ids(counts.keys)
    ranked = counts.select { |id, n| allowed.include?(id) && n.to_i.positive? }.sort_by { |id, n| [ -n.to_i, id ] }.first(TOP)
    users = User.where(id: ranked.map(&:first)).index_by(&:id)
    ranked.map { |id, n| [ users[id], n.to_i ] }.select(&:first)
  end

  def boards(now = Time.current)
    range = window(now)
    day = range.first.to_date
    {
      word_hunt: top(WordHuntFind.where(created_at: range).group(:user_id).count),
      games: top(GameAttempt.where(played_at: range).group(:user_id).sum(:score)),
      seeds: top(SeedEvent.where(created_on: day).group(:user_id).sum(:points))
    }
  end

  def html(b)
    h = HousePost.method(:h)
    section = lambda do |title, rows, unit|
      next "" if rows.empty?

      lines = rows.each_with_index.map { |(u, n), i| "<div>#{%w[🥇 🥈 🥉][i]} @#{h.(u.username)} · #{n} #{n == 1 ? unit.singularize : unit}</div>" }.join
      "<div><br></div><div><strong>#{title}</strong></div>#{lines}"
    end
    "<div><strong>Today's leaders 🏆</strong></div>" \
      "#{section.('🔎 Word Hunt', b[:word_hunt], 'words')}" \
      "#{section.('🎮 Games', b[:games], 'points')}" \
      "#{section.('🌱 Seeds', b[:seeds], 'seeds')}" \
      "<div><br></div><div>Congrats! Want your name here tomorrow? Play at brethreign.com/games 👋</div>"
  end

  def post!(now = Time.current)
    lagos_day = now.in_time_zone("Africa/Lagos").to_date
    return if lagos_day < FIRST_DAY || lagos_day.friday?
    return if DailyLeaderboard.exists?(board_on: lagos_day)

    b = boards(now)
    return if b.values.all?(&:empty?)

    DailyLeaderboard.transaction do
      board = DailyLeaderboard.create!(board_on: lagos_day)
      post = HousePost.create!(html(b), tag: TAG)
      board.update!(post: post)
      post
    end
  rescue ActiveRecord::RecordNotUnique
    nil
  end
end
