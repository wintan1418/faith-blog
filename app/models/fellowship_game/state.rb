# frozen_string_literal: true

# A Fellowship game as one player's page sees it, as JSON: sent with the
# page, over FellowshipChannel after every change (each player gets their
# own copy), and on request when a phone comes back to the app.
#
# The other player's answer is only in it once both have locked in; until
# then the page knows only whether they have.
class FellowshipGame::State
  include Rails.application.routes.url_helpers

  def initialize(game, viewer)
    @game = game
    @viewer = viewer
  end

  def as_json(*)
    g = @game
    me = @viewer.id
    other_id = g.player?(@viewer) ? g.opponent_id_of(me) : nil
    {
      id: g.id,
      # Newer states win: a slow fetch never undoes a broadcast.
      version: (g.updated_at.to_f * 1000).to_i,
      status: g.expired? ? "expired" : g.status,
      me: me,
      host: player(g.host),
      guest: g.guest && player(g.guest),
      invitee: g.invitee && player(g.invitee),
      theme: g.theme_name,
      total: g.total,
      round_index: g.round_index,
      server_now: Time.current.iso8601(3),
      expires_at: g.expires_at.iso8601,
      answer_seconds: FellowshipGame::ANSWER_SECONDS,
      other_away: g.playing? && other_id ? g.away?(other_id) : false,
      left_by_id: g.left_by_id,
      rematch: g.rematch_id && { id: g.rematch_id, host_id: FellowshipGame.where(id: g.rematch_id).pick(:host_id) },
      round: g.player?(@viewer) && g.playing? ? round(g.round_index, other_id) : nil,
      summary: g.finished? ? summary(other_id) : nil
    }
  end

  private

  def round(index, other_id)
    g = @game
    r = g.rounds[index] || {}
    p = g.passages[index]
    mine = me_key
    theirs = other_id.to_s
    revealed = g.revealed?(r)
    {
      index: index,
      passage: passage(p),
      amen: { me: r.fetch("amen", []).include?(@viewer.id), other: r.fetch("amen", []).include?(other_id), done: g.both_said_amen?(r) },
      read: { me: r.fetch("read", {}).key?(mine), other: r.fetch("read", {}).key?(theirs), me_at: r.dig("read", mine) },
      locked: { me: r.fetch("answers", {}).key?(mine), other: r.fetch("answers", {}).key?(theirs) },
      my_answer: r.dig("answers", mine, "text"),
      listen: r["listen"],
      listen_on: BibliorataAudio.enabled?,
      audio: g.audio[p.id],
      revealed: revealed,
      reveal: revealed ? reveal(index, r, other_id) : nil,
      next: { me: r.fetch("next", []).include?(@viewer.id), other: r.fetch("next", []).include?(other_id) }
    }
  end

  def reveal(index, r, other_id)
    g = @game
    echo = g.echo(index)
    host_side = @viewer.id == g.host_id
    {
      mine: host_side ? echo[:host] : echo[:guest],
      theirs: host_side ? echo[:guest] : echo[:host],
      # The verse's marks from this viewer's side: "me", "other" or "both".
      verse: echo[:verse].map { |text, mark| [ text, side(mark, host_side) ] },
      phrase: echo[:phrase],
      shared: echo[:shared],
      my_reaction: r.dig("reactions", me_key),
      their_reaction: r.dig("reactions", other_id.to_s)
    }
  end

  def side(mark, host_side)
    case mark
    when "both" then "both"
    when "host" then host_side ? "me" : "other"
    when "guest" then host_side ? "other" : "me"
    end
  end

  def summary(other_id)
    g = @game
    shared = g.shared_rounds
    same = shared.count { |i| g.echo(i)&.dig(:shared) }
    {
      date: (g.finished_at || Time.current).strftime("%-d %b").upcase,
      rows: shared.map { |i| p = g.passages[i]; { reference: p.key_reference, takeaway: p.takeaway } },
      same_heart: same,
      new_eyes: shared.size - same,
      my_prayer: g.prayers[me_key],
      their_prayer: other_id && g.prayers[other_id.to_s],
      i_prayed: g.prayed_ids.include?(@viewer.id),
      they_prayed: other_id ? g.prayed_ids.include?(other_id) : false
    }
  end

  def passage(p)
    {
      id: p.id, reference: p.reference, key_reference: p.key_reference, question: p.question,
      verses: p.verses.map { |v| { n: v.n, text: v.text } }, key_verse: p.key_verse, key_text: p.key_text
    }
  end

  def me_key = @viewer.id.to_s

  def player(user)
    { id: user.id, name: user.display_name, first: user.display_name.to_s.split.first || user.username,
      username: user.username, avatar: avatar_path(user) }
  end

  # The same picture the rest of the app shows (avatar_src: Cloudinary's
  # resized copy, or our own variant), as a path the page can load.
  def avatar_path(user)
    profile = user.profile
    return nil unless profile&.avatar&.attached?

    src = ApplicationController.helpers.avatar_src(profile, 112)
    return src if src.is_a?(String)

    src.respond_to?(:processed) ? rails_representation_path(src, only_path: true) : rails_blob_path(src, only_path: true)
  rescue StandardError
    nil
  end
end
