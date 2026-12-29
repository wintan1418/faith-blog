# frozen_string_literal: true

# Fellowship: two members read three passages together and see what the
# other saw. No scores and no right answers.
#
# One member invites a connection by name, or pings "anyone" (everyone
# online sees it, like a live quiz ping, and the first to join plays). Then
# for each passage:
#
#   1. Before the first one, both say Amen to Psalm 119:18 (God first).
#   2. Both read it (or Listen: the read-aloud starts on both phones at the
#      moment the server names). Each taps "I've read it" when done.
#   3. Each answers the passage's question on their own. An answer stays
#      private, even from the other's page, until both have locked in.
#   4. Both answers are shown side by side with the words they share; each
#      may react, and both tap Next.
#
# At the end each may leave a short prayer request, and tell the other "I
# prayed for you" (an alert). Every change is broadcast (FellowshipBroadcast)
# to each player's own stream, with the state seen from their side.
#
# A player who closes the app is never waited on forever: the other sees
# they may have gone (their page stops checking in) and can end the game,
# keeping the passages they did share.
class FellowshipGame < ApplicationRecord
  OPEN_FOR = 10.minutes
  # A soft clock on answering: shown, never enforced.
  ANSWER_SECONDS = 120
  ANSWER_LIMIT = 1200
  PRAYER_LIMIT = 200
  # The read-aloud starts this long after someone taps Listen, so both
  # phones have the moment before it arrives.
  LISTEN_LEAD = 2.5.seconds
  # A page checks in every 20 seconds; quiet for this long, it has gone.
  AWAY_AFTER = 75.seconds
  LOBBY_STREAM = QuizDuel::LOBBY_STREAM
  PUSH_LIMIT = 20
  PING_COOLDOWN = 10.minutes
  REACTIONS = {
    "amen" => "Amen",
    "unseen" => "I hadn't seen that",
    "more" => "Say more"
  }.freeze
  OPENING = { text: "Open thou mine eyes, that I may behold wondrous things out of thy law.", reference: "Psalm 119:18" }.freeze

  belongs_to :host, class_name: "User"
  belongs_to :guest, class_name: "User", optional: true
  belongs_to :invitee, class_name: "User", optional: true
  belongs_to :left_by, class_name: "User", optional: true
  has_many :notifications, as: :notifiable, dependent: :delete_all

  enum :status, { open: 0, playing: 1, finished: 2, cancelled: 3 }

  validates :theme, inclusion: { in: ->(_) { Fellowship::Passages.themes.map(&:key) + [ Fellowship::Passages::SURPRISE ] } }
  validate :three_known_passages

  before_validation :prepare, on: :create

  scope :waiting, -> { open.where(invitee_id: nil).where("expires_at > ?", Time.current) }
  scope :with_player, ->(user) { where("host_id = :id OR guest_id = :id", id: user.id) }

  def self.recent_ping_by?(user)
    where(host_id: user.id, invitee_id: nil).where("created_at > ?", PING_COOLDOWN.ago).exists?
  end

  def expired?
    open? && expires_at <= Time.current
  end

  def player?(user)
    user.present? && (user.id == host_id || (guest_id && user.id == guest_id))
  end

  def opponent_of(user)
    user.id == host_id ? guest : host
  end

  def opponent_id_of(user_id)
    user_id == host_id ? guest_id : host_id
  end

  def theme_name
    Fellowship::Passages.theme_name(theme)
  end

  def passages
    passage_ids.map { |id| Fellowship::Passages.find(id) }
  end

  def passage
    passages[round_index]
  end

  def total
    passage_ids.size
  end

  def round
    rounds[round_index] || blank_round
  end

  def ids
    [ host_id, guest_id ].compact
  end

  # ── Joining ──────────────────────────────────────────────────────

  def join_refusal(user)
    return "That fellowship has ended." if cancelled? || finished?
    return "Someone else got there first." if playing?
    return "That invite timed out." if expired?
    return "That's your own invite." if user.id == host_id
    return "That invite is for someone else." if invitee_id && invitee_id != user.id
    return "You can't play this member." if host.blocked_user_ids.include?(user.id) || user.blocked_user_ids.include?(host_id)

    nil
  end

  # First tap wins: the row lock means two members can't both get in.
  def join!(user)
    refusal = nil
    with_lock do
      refusal = join_refusal(user)
      next if refusal

      self.guest = user
      self.status = :playing
      self.started_at = Time.current
      self.rounds = [ blank_round ]
      self.seen = seen.merge(user.id.to_s => Time.current.iso8601)
      save!
    end
    return refusal if refusal

    FellowshipBroadcast.state(self)
    FellowshipBroadcast.ping_gone(self)
    nil
  end

  def cancel!(user)
    return false unless open? && user.id == host_id

    update!(status: :cancelled)
    FellowshipBroadcast.state(self)
    FellowshipBroadcast.ping_gone(self)
    true
  end

  # ── Each step ────────────────────────────────────────────────────
  # Every step takes the row lock, changes this round's hash and broadcasts.
  # Each returns true when it changed something.

  def amen!(user)
    step(user) do |r, me|
      next false if r["amen"].include?(me) || round_index.positive?

      r["amen"] << me
    end
  end

  def both_said_amen?(r = round)
    round_index.positive? || (r["amen"] & ids).size == 2
  end

  # Starts the read-aloud on both phones at the same moment.
  def listen!(user)
    step(user) do |r, me|
      next false unless both_said_amen?(r) && !r["read"].key?(me.to_s)

      r["listen"] = { "at" => LISTEN_LEAD.from_now.iso8601(3), "by" => me }
    end
  end

  def read!(user)
    step(user) do |r, me|
      next false unless both_said_amen?(r) && !r["read"].key?(me.to_s)

      r["read"][me.to_s] = Time.current.iso8601
    end
  end

  # Locks in an answer. Blank answers don't count.
  def answer!(user, text)
    text = text.to_s.strip.first(ANSWER_LIMIT)
    return false if text.blank?

    step(user) do |r, me|
      next false unless r["read"].key?(me.to_s) && !r["answers"].key?(me.to_s)

      r["answers"][me.to_s] = { "text" => text, "at" => Time.current.iso8601 }
    end
  end

  def revealed?(r = round)
    (r["answers"].keys & ids.map(&:to_s)).size == 2
  end

  def react!(user, reaction)
    return false unless REACTIONS.key?(reaction.to_s)

    step(user) do |r, me|
      next false unless revealed?(r)

      r["reactions"][me.to_s] = reaction.to_s
    end
  end

  # Ready for the next passage; when both are, it opens (or the game ends).
  def next!(user)
    step(user) do |r, me|
      next false unless revealed?(r) && !r["next"].include?(me)

      r["next"] << me
      if (r["next"] & ids).size == 2
        if round_index + 1 >= total
          finish
        else
          self.round_index += 1
          self.rounds = rounds + [ blank_round ]
        end
      end
      true
    end
  end

  # Ends a game early: a player leaving, or the other one when their partner
  # has gone quiet. The end card keeps the passages they did share.
  def leave!(user)
    changed = false
    with_lock do
      next unless playing? && player?(user)

      self.left_by_id = away?(opponent_id_of(user.id)) ? opponent_id_of(user.id) : user.id
      finish
      save!
      changed = true
    end
    FellowshipBroadcast.state(self) if changed
    changed
  end

  def prayer!(user, text)
    text = text.to_s.squish.first(PRAYER_LIMIT)
    return false if text.blank? || !player?(user) || !(playing? || finished?)

    with_lock { update!(prayers: prayers.merge(user.id.to_s => text)) }
    FellowshipBroadcast.state(self)
    true
  end

  # "I prayed for you": once per game, an alert to the other player.
  def prayed!(user)
    other = nil
    with_lock do
      next unless finished? && player?(user) && guest_id && !prayed_ids.include?(user.id)

      update!(prayed_ids: prayed_ids + [ user.id ])
      other = opponent_of(user)
    end
    return false unless other

    Notification.create(user: other, actor: user, notifiable: self, notification_type: :fellowship_prayed)
    FellowshipBroadcast.state(self)
    true
  end

  # Again with the same person: three passages neither has had in this game,
  # offered to the other one.
  def again!(user)
    return nil unless finished? && player?(user) && guest_id
    return FellowshipGame.find_by(id: rematch_id) if rematch_id

    fresh = nil
    with_lock do
      next fresh = FellowshipGame.find_by(id: rematch_id) if rematch_id

      other = opponent_of(user)
      fresh = FellowshipGame.create!(host: user, invitee: other, theme: Fellowship::Passages::SURPRISE,
                                     passage_ids: Fellowship::Passages.pick(Fellowship::Passages::SURPRISE, skip: passage_ids))
      update!(rematch_id: fresh.id)
    end
    FellowshipBroadcast.invite(fresh)
    Notification.create(user: fresh.invitee, actor: user, notifiable: fresh, notification_type: :fellowship_invite)
    FellowshipAudioJob.perform_later(fresh)
    FellowshipBroadcast.state(self)
    fresh
  end

  # ── Presence ─────────────────────────────────────────────────────

  # A page checking in. One SQL update, so it never fights a step's lock.
  def seen_by!(user)
    return unless player?(user) || invitee_id == user.id

    stamp = Time.current.iso8601
    self.class.where(id: id).update_all([ "seen = jsonb_set(seen, ARRAY[?]::text[], to_jsonb(?::text))", user.id.to_s, stamp ])
    seen[user.id.to_s] = stamp
  end

  def away?(user_id)
    return false unless user_id

    # A page that has never checked in hasn't gone anywhere yet.
    at = seen[user_id.to_s]
    at.present? && Time.zone.parse(at) < AWAY_AFTER.ago
  end

  # ── Reading ──────────────────────────────────────────────────────

  # What the two answers share in a revealed round (Fellowship::Echo).
  def echo(index = round_index)
    r = rounds[index]
    return nil unless r && revealed?(r) && (p = passages[index])

    Fellowship::Echo.new(r.dig("answers", host_id.to_s, "text"), r.dig("answers", guest_id.to_s, "text"), p.key_text).call
  end

  # Rounds both answered, for the end card.
  def shared_rounds
    rounds.each_index.select { |i| revealed?(rounds[i]) }
  end

  def state_for(user)
    FellowshipGame::State.new(self, user).as_json
  end

  # Members who finished a fellowship with this one most recently, newest first.
  def self.recent_partner_ids(user, limit: 10)
    finished.with_player(user).where.not(guest_id: nil).order(finished_at: :desc).limit(limit * 2)
            .pluck(:host_id, :guest_id).map { |h, g| h == user.id ? g : h }.uniq.first(limit)
  end

  private

  # One step: lock, change this round, save, broadcast.
  def step(user)
    changed = false
    with_lock do
      next unless playing? && player?(user)

      index = round_index
      r = round.deep_dup
      result = yield(r, user.id)
      next if result == false

      # (next! may have opened the following round inside the block.)
      list = rounds.dup
      list[index] = r
      self.rounds = list
      self.seen = seen.merge(user.id.to_s => Time.current.iso8601)
      save!
      changed = true
    end
    FellowshipBroadcast.state(self) if changed
    changed
  end

  def blank_round
    { "amen" => [], "read" => {}, "answers" => {}, "reactions" => {}, "next" => [], "listen" => nil }
  end

  def finish
    self.status = :finished
    self.finished_at = Time.current
  end

  def prepare
    self.expires_at ||= OPEN_FOR.from_now
    self.passage_ids = Fellowship::Passages.pick(theme) if passage_ids.blank? && Fellowship::Passages.valid_theme?(theme)
  end

  def three_known_passages
    return if passage_ids.size == Fellowship::Passages::ROUNDS && passage_ids.all? { |id| Fellowship::Passages.find(id) }

    errors.add(:passage_ids, "must be three known passages")
  end
end
