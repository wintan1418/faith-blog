import { Controller } from "@hotwired/stimulus"
import consumer from "../channels/consumer"
import { icon } from "../helpers/game_icons"

// A live Bible Quiz match (QuizDuel). The server owns the match: this page
// renders the state it sends (on load, then over QuizDuelChannel), sends the
// player's answer, and closes a turn whose time ran out so a player who
// left never freezes the round.
const REVEAL_MS = 1800

export default class extends Controller {
  static targets = ["stage"]
  static values = {
    state: Object, me: Number, player: Boolean, csrf: String,
    answerUrl: String, joinUrl: String, cancelUrl: String, rematchUrl: String,
    newUrl: String, gamesUrl: String
  }

  connect() {
    this.state = this.stateValue
    this.clockOffset = this.offsetFrom(this.state)
    this.subscription = consumer.subscriptions.create(
      { channel: "QuizDuelChannel", duel_id: this.state.id },
      { received: (data) => this.receive(data) }
    )
    this.render()
  }

  disconnect() {
    this.stopTimers()
    clearTimeout(this.revealTimer)
    this.subscription?.unsubscribe()
  }

  // ── Server state ──────────────────────────────────────────────
  receive(data) {
    if (!data || data.id !== this.state.id) return
    this.apply(data)
  }

  apply(next) {
    const before = this.state
    this.state = next
    this.clockOffset = this.offsetFrom(next)

    // A new answer: show it to both players before the next question.
    const answered = next.answers.length > before.answers.length && next.answers[next.answers.length - 1]
    if (answered) {
      this.reveal(answered)
      return
    }
    if (!this.revealing) this.render()
  }

  offsetFrom(state) {
    return state.server_now ? new Date(state.server_now).getTime() - Date.now() : 0
  }

  now() { return Date.now() + this.clockOffset }

  // ── Rendering ─────────────────────────────────────────────────
  render() {
    this.stopTimers()
    const s = this.state
    if (s.status === "open") return this.renderOpen()
    if (s.status === "playing" && !this.amPlayer) return this.renderTaken()
    if (s.status === "playing") return this.renderTurn()
    if (s.status === "finished") return this.renderResult()
    return this.renderEnded()
  }

  get isHost() { return this.meValue === this.state.host.id }
  get amPlayer() { return this.isHost || this.state.guest?.id === this.meValue }

  renderOpen() {
    const s = this.state
    if (this.isHost) {
      const rematch = s.invitee_id
      this.stageTarget.innerHTML = `
        <div class="duel-card duel-wait">
          <span class="duel-pulse" aria-hidden="true">${icon("send")}</span>
          <h2 class="duel-h">${rematch ? "Rematch offered" : "Ping sent"}</h2>
          <p class="duel-sub">${rematch ? "Waiting for them to accept." : "Everyone online can see it, and your brethren got a notification. The first to join plays you."}</p>
          <p class="duel-meta">${this.escape(s.theme)}${s.difficulty ? ` · ${this.escape(s.difficulty)}` : ""} · <span data-countdown>…</span></p>
          <form method="post" action="${this.cancelUrlValue}" class="duel-actions">
            <input type="hidden" name="authenticity_token" value="${this.csrfValue}">
            <button type="submit" class="fc-btn fc-btn-secondary">Cancel</button>
          </form>
        </div>`
      this.tickCountdown()
      return
    }
    const mine = !s.invitee_id || s.invitee_id === this.meValue
    this.stageTarget.innerHTML = `
      <div class="duel-card duel-wait">
        <span class="duel-pulse" aria-hidden="true">${icon("trophy")}</span>
        <h2 class="duel-h">${this.escape(s.host.name)} ${s.invitee_id ? "wants a rematch" : "wants a match"}</h2>
        <p class="duel-meta">Bible Quiz · ${this.escape(s.theme)} · ${s.total || 10} questions, taking turns · <span data-countdown>…</span></p>
        ${mine ? `
          <form method="post" action="${this.joinUrlValue}" class="duel-actions">
            <input type="hidden" name="authenticity_token" value="${this.csrfValue}">
            <button type="submit" class="fc-btn fc-btn-primary duel-join">Join the match ${icon("arrowright")}</button>
          </form>` : `<p class="duel-sub">This match is for someone else.</p>`}
      </div>`
    this.tickCountdown()
  }

  tickCountdown() {
    const el = this.stageTarget.querySelector("[data-countdown]")
    const update = () => {
      const left = Math.max(0, Math.round((new Date(this.state.expires_at).getTime() - this.now()) / 1000))
      if (el) el.textContent = left > 0 ? `open for ${Math.floor(left / 60)}:${String(left % 60).padStart(2, "0")}` : "timed out"
      if (left <= 0) {
        this.stopTimers()
        this.state = { ...this.state, status: "expired" }
        this.render()
      }
    }
    update()
    this.clock = setInterval(update, 1000)
  }

  scoreboard() {
    const s = this.state
    const side = (p, score, turn) => `
      <div class="duel-player ${turn ? "is-turn" : ""} ${p?.id === this.meValue ? "is-me" : ""}">
        <span class="duel-avatar" aria-hidden="true">${this.escape(this.initial(p?.name))}</span>
        <span class="duel-name">${p?.id === this.meValue ? "You" : this.escape(p?.name || "…")}</span>
        <span class="duel-score">${score}</span>
      </div>`
    return `
      <div class="duel-board">
        ${side(s.host, s.host_score, s.turn_user_id === s.host.id)}
        <span class="duel-vs">vs</span>
        ${side(s.guest, s.guest_score, s.guest && s.turn_user_id === s.guest.id)}
      </div>`
  }

  renderTurn() {
    const s = this.state
    const q = s.questions.find(x => x.index === s.turn_index)
    if (!q) return
    const mine = s.turn_user_id === this.meValue
    const turnName = s.turn_user_id === s.host.id ? s.host.name : s.guest?.name
    this.stageTarget.innerHTML = `
      ${this.scoreboard()}
      <div class="duel-card">
        <div class="duel-hud">
          <span>Question ${s.turn_index + 1} / ${s.total}</span>
          <span class="duel-turn ${mine ? "is-mine" : ""}">${mine ? "Your turn" : `${this.escape(turnName)} is answering`}</span>
        </div>
        <div class="duel-timer" aria-hidden="true"><span data-timer-bar></span></div>
        <h2 class="duel-prompt">${this.escape(q.prompt)}</h2>
        <div class="duel-choices">
          ${q.choices.map((c, i) => `
            <button type="button" class="fc-quiz-choice duel-choice" data-choice="${i}"
                    data-action="click->quiz-duel#pick" ${mine ? "" : "disabled"}>
              <span class="fc-quiz-choice-letter">${String.fromCharCode(65 + i)}</span>
              <span class="fc-quiz-choice-text">${this.escape(c)}</span>
            </button>`).join("")}
        </div>
        <p class="duel-seconds" data-seconds></p>
      </div>`
    this.sent = false
    // Bring the board up to the top once, when play starts, so the choices
    // are on screen on a phone.
    if (!this.scrolled) {
      this.scrolled = true
      this.element.scrollIntoView({ block: "start", behavior: "smooth" })
    }
    this.runTurnClock(mine)
  }

  runTurnClock(mine) {
    const s = this.state
    const deadline = new Date(s.turn_deadline).getTime()
    const total = s.turn_seconds * 1000
    const bar = this.stageTarget.querySelector("[data-timer-bar]")
    const label = this.stageTarget.querySelector("[data-seconds]")
    const index = s.turn_index
    const tick = () => {
      const left = deadline - this.now()
      if (bar) bar.style.width = `${Math.max(0, Math.min(100, (left / total) * 100))}%`
      if (label) label.textContent = left > 0 ? `${Math.ceil(Math.min(left, total) / 1000)}s` : (mine ? "Time's up" : "Waiting…")
      if (left <= 0 && mine && !this.sent) this.send(index, null, true)
      // The other player has left or lost signal: close their turn.
      if (left <= -3500 && !mine && !this.sent) this.send(index, null, true)
    }
    tick()
    this.clock = setInterval(tick, 200)
  }

  pick(event) {
    const choice = Number(event.currentTarget.dataset.choice)
    this.stageTarget.querySelectorAll(".duel-choice").forEach(b => { b.disabled = true })
    event.currentTarget.classList.add("is-picked")
    this.send(this.state.turn_index, choice, false)
  }

  async send(index, choice, timeout) {
    if (this.sent) return
    this.sent = true
    try {
      const response = await fetch(this.answerUrlValue, {
        method: "POST",
        credentials: "same-origin",
        headers: { "Content-Type": "application/json", "Accept": "application/json", "X-CSRF-Token": this.csrfValue },
        body: JSON.stringify({ index, choice, timeout })
      })
      const payload = await response.json()
      // The broadcast usually arrives first; this covers a dropped one.
      if (payload.state && payload.state.answers.length > this.state.answers.length) {
        this.apply(payload.state)
      } else if (!payload.ok) {
        // Too early to close the other player's turn: try again shortly.
        setTimeout(() => { if (this.state.turn_index === index) this.sent = false }, 1000)
      }
    } catch {
      this.sent = false
    }
  }

  reveal(answer) {
    this.stopTimers()
    clearTimeout(this.revealTimer)
    this.revealing = true
    const s = this.state
    const q = s.questions.find(x => x.index === answer.index)
    const who = answer.user_id === this.meValue ? "You" : (answer.user_id === s.host.id ? s.host.name : s.guest?.name)
    const verdict = answer.choice === null ? `${this.escape(who)} ran out of time.`
                  : answer.correct ? `${this.escape(who)} got it right.` : `${this.escape(who)} missed it.`
    this.stageTarget.innerHTML = `
      ${this.scoreboard()}
      <div class="duel-card ${answer.correct ? "is-correct" : "is-wrong"}">
        <div class="duel-hud"><span>Question ${answer.index + 1} / ${s.total}</span></div>
        <h2 class="duel-prompt">${this.escape(q?.prompt || "")}</h2>
        <p class="duel-verdict ${answer.correct ? "is-right" : "is-miss"}">
          ${answer.correct ? icon("check") : icon("x")} ${verdict}
          ${q?.reference ? `<span class="duel-ref">${this.escape(q.reference)}</span>` : ""}
        </p>
        <div class="duel-choices">
          ${(q?.choices || []).map((c, i) => `
            <div class="fc-quiz-choice duel-choice ${i === q.correct_index ? "is-correct" : ""} ${i === answer.choice && !answer.correct ? "is-wrong" : ""}">
              <span class="fc-quiz-choice-letter">${String.fromCharCode(65 + i)}</span>
              <span class="fc-quiz-choice-text">${this.escape(c)}</span>
            </div>`).join("")}
        </div>
      </div>`
    this.revealTimer = setTimeout(() => {
      this.revealing = false
      this.render()
    }, REVEAL_MS)
  }

  renderResult() {
    const s = this.state
    const won = s.winner_id === this.meValue
    const tie = !s.winner_id
    const winner = s.winner_id === s.host.id ? s.host : s.guest
    const headline = !this.amPlayer ? (tie ? "It's a tie" : `${this.escape(winner?.name)} won`)
                   : tie ? "It's a tie" : won ? "You won" : `${this.escape(winner?.name)} won`
    const rematch = this.amPlayer && s.rematch
    const offeredToMe = rematch && rematch.host_id !== this.meValue
    const rematchUrl = offeredToMe ? `${this.newUrlValue}/${rematch.id}/join` : this.rematchUrlValue
    this.stageTarget.innerHTML = `
      ${this.scoreboard()}
      <div class="duel-card duel-result">
        <span class="duel-medal" aria-hidden="true">${icon(won ? "trophy" : tie ? "award" : "sprout")}</span>
        <h2 class="duel-h">${headline}</h2>
        <p class="duel-sub">${s.host_score} to ${s.guest_score} · ${this.escape(s.theme)}</p>
        <div class="duel-actions">
          ${this.amPlayer ? `
            <form method="post" action="${rematchUrl}">
              <input type="hidden" name="authenticity_token" value="${this.csrfValue}">
              <button type="submit" class="fc-btn fc-btn-primary">${icon("rotateccw")} ${offeredToMe ? "Accept the rematch" : "Rematch"}</button>
            </form>` : ""}
          <a href="${this.gamesUrlValue}" class="fc-btn fc-btn-secondary">Games</a>
        </div>
        ${offeredToMe ? `<p class="duel-sub duel-rematch-note">${this.escape(this.opponentName())} wants a rematch.</p>` : ""}
      </div>`
  }

  renderTaken() {
    const s = this.state
    this.stageTarget.innerHTML = `
      <div class="duel-card duel-wait">
        <h2 class="duel-h">Someone else got there first</h2>
        <p class="duel-sub">${this.escape(s.host.name)} is playing ${this.escape(s.guest?.name)} right now.</p>
        <div class="duel-actions">
          <form method="post" action="${this.newUrlValue}">
            <input type="hidden" name="authenticity_token" value="${this.csrfValue}">
            <button type="submit" class="fc-btn fc-btn-primary">${icon("send")} Send your own ping</button>
          </form>
          <a href="${this.gamesUrlValue}" class="fc-btn fc-btn-secondary">Games</a>
        </div>
      </div>`
  }

  opponentName() {
    const s = this.state
    return this.isHost ? s.guest?.name : s.host.name
  }

  renderEnded() {
    const s = this.state
    const text = s.status === "expired" ? "Nobody joined in time." : "This match was cancelled."
    this.stageTarget.innerHTML = `
      <div class="duel-card duel-wait">
        <h2 class="duel-h">${text}</h2>
        <p class="duel-sub">Try again when more people are online, or play a solo round.</p>
        <div class="duel-actions">
          <form method="post" action="${this.newUrlValue}">
            <input type="hidden" name="authenticity_token" value="${this.csrfValue}">
            <button type="submit" class="fc-btn fc-btn-primary">${icon("send")} Ping again</button>
          </form>
          <a href="${this.gamesUrlValue}" class="fc-btn fc-btn-secondary">Games</a>
        </div>
      </div>`
  }

  // ── Helpers ───────────────────────────────────────────────────
  stopTimers() {
    clearInterval(this.clock)
    this.clock = null
  }

  initial(name) {
    return (name || "?").trim().charAt(0).toUpperCase()
  }

  escape(value) {
    return String(value ?? "").replace(/[&<>"']/g, ch => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[ch]))
  }
}
