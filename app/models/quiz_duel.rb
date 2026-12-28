# frozen_string_literal: true

# A live quiz match between two members, in any of QuizDuel::Games. One
# member pings ("who wants a match?"), everyone online sees it, and the
# first to tap Join plays. They take turns: the host answers the even
# questions, the guest the odd ones, TURN_SECONDS each, a point for every
# right answer. The server holds the answers, so a player's page never sees
# the right choice before answering.
#
# A race game (Word Hunt) is played at once instead: both players search the
# match's own grid for RACE_SECONDS, and each word scores for whoever finds
# it first. Its finds are kept in `answers` too, one per word.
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
  # How many brethren one ping buzzes (QuizDuelInviteJob), and how often a
  # member's pings buzz anyone.
  PUSH_LIMIT = 20
  PING_COOLDOWN = 10.minutes
  # A player who has missed this many turns in a row has probably left: the
  # other player may then end the match and take the win.
  MISSED_TO_CLAIM = 2
  RACE_SECONDS = 180

  belongs_to :host, class_name: "User"
  belongs_to :guest, class_name: "User", optional: true
  belongs_to :invitee, class_name: "User", optional: true
  belongs_to :winner, class_name: "User", optional: true
  belongs_to :left_by, class_name: "User", optional: true
  has_many :notifications, as: :notifiable, dependent: :delete_all
  has_one :word_hunt, dependent: :destroy

  enum :status, { open: 0, playing: 1, finished: 2, cancelled: 3 }

  validates :game, inclusion: { in: ->(_) { QuizDuel::Games.keys } }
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

  def game_definition
    QuizDuel::Games.fetch(game)
  end

  def game_name
    game_definition.name
  end

  def race?
    game_definition.race
  end

  # The round's questions. Matches from before rounds were stored kept only
  # question bank ids.
  def questions
    return round if round.present?

    QuizDuel::Games.from_bank(BibleQuizQuestion.where(id: question_ids).index_by(&:id).values_at(*question_ids).compact)
  end

  def total
    return word_hunt&.words&.size || WordHunt::Generator::MATCH_WORDS if race?

    questions.size
  end

  def turn_user_id
    return nil unless playing? && !race?

    turn_index.even? ? host_id : guest_id
  end

  # When this turn's time runs out; in a race, when the race does.
  def turn_deadline
    turn_started_at && turn_started_at + (race? ? RACE_SECONDS : TURN_SECONDS).seconds
  end

  # "The Cross", "Any theme", or nil for a game without themes.
  def theme_label
    return nil unless game_definition.themed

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
    refusal = join_refusal(user)
    return refusal if refusal
    return join_race!(user) if race?

    # An AI round that isn't ready yet is written before taking the lock, so
    # nobody waits on the AI while the match is locked.
    prepared = round.presence || build_round
    refusal = nil
    with_lock do
      refusal = join_refusal(user)
      next if refusal

      rows = round.presence || prepared
      if rows.empty?
        refusal = "We couldn't get questions for that match. Try again in a moment."
        next
      end

      ids = rows.filter_map { |q| q["question_id"] }
      update!(guest: user, status: :playing, round: rows, question_ids: ids, turn_index: 0,
              turn_started_at: FIRST_TURN_LEAD.from_now)
      [ host, user ].each { |player| BibleQuizQuestion.mark_seen!(user: player, question_ids: ids) } if ids.any?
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
    return finish_race! if race?

    counted = false
    with_lock do
      next unless playing? && player?(user) && index == turn_index

      if timeout
        next unless user.id == turn_user_id || Time.current >= turn_deadline + TIMEOUT_GRACE
        choice = nil
      else
        next unless user.id == turn_user_id
      end

      question = questions[index]
      correct = question.present? && !choice.nil? && choice == question["correct_index"]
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

      fresh = QuizDuel.create!(host: user, invitee: opponent_of(user), game: game, theme: theme, difficulty: difficulty)
      QuizDuelRoundJob.perform_later(fresh) if fresh.game_definition.prepare_ahead
      update!(rematch_id: fresh.id)
    end
    QuizDuelBroadcast.state(self)
    fresh
  end

  # The player who may claim the match because the other one left, if any.
  def claimable_by_id
    return nil unless playing?

    [ host_id, guest_id ].find do |id|
      other = id == host_id ? guest_id : host_id
      theirs = answers.select { |a| a["user_id"] == other }.last(MISSED_TO_CLAIM)
      theirs.size == MISSED_TO_CLAIM && theirs.all? { |a| a["choice"].nil? }
    end
  end

  def claim!(user)
    claimed = false
    with_lock do
      next unless claimable_by_id == user.id

      update!(status: :finished, finished_at: Time.current, winner_id: user.id, left_by_id: opponent_of(user).id)
      claimed = true
    end
    QuizDuelBroadcast.state(self) if claimed
    claimed
  end

  # Whether this player may still score in the race: it has started and
  # its time isn't up.
  def race_open_for?(user)
    race? && playing? && player?(user) && turn_started_at <= Time.current && Time.current <= turn_deadline
  end

  # A word found in the race (a WordHuntFind; the hunt allows each word
  # once). The last word, or the end of time, finishes the match.
  def word_found!(find)
    counted = false
    with_lock do
      next unless playing? && player?(find.user)

      self.answers = answers + [ { "index" => answers.size, "user_id" => find.user_id, "word" => find.word, "correct" => true } ]
      find.user_id == host_id ? self.host_score += 1 : self.guest_score += 1
      finish_round if answers.size >= total
      save!
      counted = true
    end
    QuizDuelBroadcast.state(self) if counted
    counted
  end

  # Ends a race whose time is up (QuizDuelRaceEndJob, or either page when
  # its clock runs out). Returns true when it ended it.
  def finish_race!
    ended = false
    with_lock do
      next unless race? && playing? && Time.current >= turn_deadline

      finish_round
      save!
      ended = true
    end
    QuizDuelBroadcast.state(self) if ended
    ended
  end

  # Matches this member has finished: { won:, lost:, tied: }.
  def self.record_for(user)
    rows = finished.where("host_id = :id OR guest_id = :id", id: user.id).pluck(:winner_id)
    { won: rows.count(user.id), lost: rows.count { |w| w && w != user.id }, tied: rows.count(nil) }
  end

  def state
    QuizDuel::State.new(self).as_json
  end

  private

  # Both players start together after FIRST_TURN_LEAD, on a grid of their own.
  def join_race!(user)
    refusal = nil
    with_lock do
      refusal = join_refusal(user)
      next if refusal

      update!(guest: user, status: :playing, turn_index: 0, turn_started_at: FIRST_TURN_LEAD.from_now)
      WordHunt::Generator.create_for_match!(self)
    end
    return refusal if refusal

    QuizDuelRaceEndJob.set(wait_until: turn_deadline + 1.second).perform_later(self)
    QuizDuelBroadcast.state(self)
    QuizDuelBroadcast.ping_gone(self)
    nil
  end

  # An AI game's round that wasn't ready yet is written now (about 8 seconds);
  # a bank game's round is drawn now, fresh for the host.
  def build_round
    game_definition.build(self)
  rescue StandardError => e
    Rails.logger.warn("[QuizDuel] round for #{game} failed: #{e.class}: #{e.message}")
    []
  end

  def finish_round
    self.status = :finished
    self.finished_at = Time.current
    self.winner_id = if host_score > guest_score then host_id
    elsif guest_score > host_score then guest_id
    end
  end

  def set_expiry
    self.expires_at ||= OPEN_FOR.from_now
  end
end
