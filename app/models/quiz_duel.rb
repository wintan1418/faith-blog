# frozen_string_literal: true

# A live Bible Quiz match between two members. One member pings ("who wants a
# match?"), everyone online sees it, and the first to tap Join plays. They
# take turns: the host answers the even questions, the guest the odd ones,
# TURN_SECONDS each, a point for every right answer. The server holds the
# answers, so a player's page never sees the right choice before answering.
class QuizDuel < ApplicationRecord
  QUESTIONS = 10
  TURN_SECONDS = 20
  # The other player may skip a turn that ran out a little after it did,
  # so a closed app or a lost signal never freezes the match.
  TIMEOUT_GRACE = 3.seconds
  OPEN_FOR = 5.minutes
  # Each turn's clock starts after both players have seen the last answer
  # (the page shows it for about two seconds), and the first one after the
  # joiner's page has loaded.
  REVEAL_PAUSE = 2.seconds
  FIRST_TURN_LEAD = 3.seconds
  LOBBY_STREAM = "quiz_duel_lobby"
  # How many brethren one ping buzzes, and how often a member may ping.
  PUSH_LIMIT = 20
  PING_COOLDOWN = 10.minutes

  belongs_to :host, class_name: "User"
  belongs_to :guest, class_name: "User", optional: true
  belongs_to :invitee, class_name: "User", optional: true
  belongs_to :winner, class_name: "User", optional: true
  has_many :notifications, as: :notifiable, dependent: :delete_all

  enum :status, { open: 0, playing: 1, finished: 2, cancelled: 3 }

  validates :theme, inclusion: { in: ->(_) { Ai::Bible::QuizGenerator::THEMES.keys } }, allow_nil: true
  validates :difficulty, inclusion: { in: ->(_) { Ai::Bible::QuizGenerator::DIFFICULTIES } }, allow_nil: true

  before_validation :set_expiry, on: :create

  # Pings still waiting for a partner.
  scope :waiting, -> { open.where(invitee_id: nil).where("expires_at > ?", Time.current) }

  def self.recent_ping_by?(user)
    where(host_id: user.id, invitee_id: nil).where("created_at > ?", PING_COOLDOWN.ago).exists?
  end

  def expired?
    open? && expires_at <= Time.current
  end

  def player?(user)
    user.present? && (user.id == host_id || user.id == guest_id)
  end

  def opponent_of(user)
    user.id == host_id ? guest : host
  end

  def total
    question_ids.size
  end

  def turn_user_id
    return nil unless playing?

    turn_index.even? ? host_id : guest_id
  end

  def turn_deadline
    turn_started_at && turn_started_at + TURN_SECONDS.seconds
  end

  def theme_label
    theme.present? ? theme.titleize : "Any theme"
  end

  # Whether this member may take the match. Returns nil when they can, or a
  # reason they can't.
  def join_refusal(user)
    return "That match has ended." if cancelled? || finished?
    return "Someone else got there first." if playing?
    return "That ping timed out." if expired?
    return "That's your own match." if user.id == host_id
    return "That match is for someone else." if invitee_id && invitee_id != user.id
    return "You can't play this member." if host.blocked_user_ids.include?(user.id)

    nil
  end

  # First tap wins: the row lock means two members tapping Join at once
  # can't both get in.
  def join!(user)
    refusal = nil
    with_lock do
      refusal = join_refusal(user)
      next if refusal

      rows = BibleQuizQuestion.serve_round(user: host, theme: theme, difficulty: difficulty, count: QUESTIONS)
      rows = rows.first(rows.size - (rows.size % 2)) # an even round: the same number of turns each
      if rows.empty?
        refusal = "We couldn't find questions for that theme. Try another one."
        next
      end

      ids = rows.map(&:id)
      update!(guest: user, status: :playing, question_ids: ids, turn_index: 0, turn_started_at: FIRST_TURN_LEAD.from_now)
      [ host, user ].each { |player| BibleQuizQuestion.mark_seen!(user: player, question_ids: ids) }
    end
    return refusal if refusal

    QuizDuelBroadcast.state(self)
    QuizDuelBroadcast.ping_gone(self)
    nil
  end

  # One answer for the question at `index`. The player whose turn it is
  # answers; either player may close a turn whose time ran out (choice nil).
  # Returns true when the answer counted.
  def answer!(user:, index:, choice:, timeout: false)
    counted = false
    with_lock do
      next unless playing? && player?(user) && index == turn_index

      if timeout
        next unless user.id == turn_user_id || Time.current >= turn_deadline + TIMEOUT_GRACE
        choice = nil
      else
        next unless user.id == turn_user_id
      end

      question = BibleQuizQuestion.find_by(id: question_ids[index])
      correct = question.present? && !choice.nil? && choice == question.correct_index
      by = turn_user_id
      self.answers = answers + [ { "index" => index, "user_id" => by, "choice" => choice, "correct" => correct } ]
      if correct
        by == host_id ? self.host_score += 1 : self.guest_score += 1
      end
      self.turn_index += 1
      self.turn_started_at = REVEAL_PAUSE.from_now
      finish_round if turn_index >= total
      save!
      counted = true
    end
    QuizDuelBroadcast.state(self) if counted
    counted
  end

  def cancel!(user)
    return false unless open? && user.id == host_id

    update!(status: :cancelled)
    QuizDuelBroadcast.state(self)
    QuizDuelBroadcast.ping_gone(self)
    true
  end

  # A fresh match for the same two players, offered to the other one.
  def rematch!(user)
    return nil unless finished? && player?(user)
    return QuizDuel.find_by(id: rematch_id) if rematch_id

    fresh = nil
    with_lock do
      next fresh = QuizDuel.find_by(id: rematch_id) if rematch_id

      fresh = QuizDuel.create!(host: user, invitee: opponent_of(user), theme: theme, difficulty: difficulty)
      update!(rematch_id: fresh.id)
    end
    QuizDuelBroadcast.state(self)
    fresh
  end

  # Buzz the host's brethren who have been around lately, so a ping still
  # finds someone when nobody's on the site this minute.
  def notify_brethren!
    ids = host.connections.map(&:id) - host.blocked_user_ids
    return if ids.empty?

    User.where(id: ids).where(last_seen_at: 14.days.ago..).order(last_seen_at: :desc).limit(PUSH_LIMIT).each do |member|
      Notification.create(user: member, actor: host, notifiable: self, notification_type: :quiz_duel_invite)
    end
  end

  # Everything a player's page needs, without the right answer to any
  # question still to be played.
  def state
    rows = BibleQuizQuestion.where(id: question_ids).index_by(&:id)
    questions = question_ids.each_with_index.filter_map do |id, i|
      row = rows[id]
      next unless row && i <= turn_index

      item = { index: i, prompt: row.prompt, choices: row.choices }
      if i < turn_index || finished?
        item.merge!(correct_index: row.correct_index, reference: row.reference, explanation: row.explanation)
      end
      item
    end

    {
      id: id,
      status: expired? ? "expired" : status,
      theme: theme_label,
      difficulty: difficulty,
      host: player_json(host),
      guest: guest && player_json(guest),
      invitee_id: invitee_id,
      total: total,
      turn_index: turn_index,
      turn_user_id: turn_user_id,
      turn_seconds: TURN_SECONDS,
      turn_deadline: turn_deadline&.iso8601(3),
      server_now: Time.current.iso8601(3),
      expires_at: expires_at.iso8601,
      host_score: host_score,
      guest_score: guest_score,
      winner_id: winner_id,
      rematch: rematch_id && { id: rematch_id, host_id: QuizDuel.where(id: rematch_id).pick(:host_id) },
      answers: answers,
      questions: questions
    }
  end

  private

  def finish_round
    self.status = :finished
    self.finished_at = Time.current
    self.winner_id = if host_score > guest_score then host_id
    elsif guest_score > host_score then guest_id
    end
  end

  def player_json(user)
    { id: user.id, name: user.display_name, username: user.username }
  end

  def set_expiry
    self.expires_at ||= OPEN_FOR.from_now
  end
end
