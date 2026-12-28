import { Controller } from "@hotwired/stimulus"
import { Turbo } from "@hotwired/turbo-rails"
import consumer from "../channels/consumer"

// A live Bible Quiz match (QuizDuel). The server owns the match; this page
// shows the state it sends and sends the player's answers.
//
// - State arrives with the page, over QuizDuelChannel after every change,
//   and from the JSON endpoint whenever the connection comes back or the
//   phone returns to the app (a backgrounded app misses broadcasts).
// - The markup lives in the page's <template data-screen> elements: render()
//   clones one, fills its data-slot text and shows or hides its data-part
//   pieces. No HTML is built here.
// - Either page closes a turn whose time ran out, so a player who left never
//   freezes the round; after two missed turns the other may claim the match.
// - A race game (Word Hunt) has no turns: the grid (data-quiz-duel-target
//   "race", run by word_hunt_controller) is blurred until the start, then
//   both play at once; this page shows the score and the clock, and either
//   page ends the race when time is up.
const REVEAL_MS = 1800
const WARN_MS = 5000
const OTHER_TIMEOUT_MS = 3500 // past the deadline, matching QuizDuel::TIMEOUT_GRACE

export default class extends Controller {
  static targets = ["stage", "template", "race"]
  static values = {
    state: Object, me: Number, csrf: String,
    stateUrl: String, answerUrl: String, claimUrl: String, duelsUrl: String
  }

  connect() {
    this.state = this.stateValue
    this.syncClock(this.state)
    this.subscription = consumer.subscriptions.create(
      { channel: "QuizDuelChannel", duel_id: this.state.id },
      {
        received: (data) => this.apply(data),
        connected: () => this.resync()
      }
    )
    this.onVisible = () => { if (document.visibilityState === "visible") this.resync() }
    document.addEventListener("visibilitychange", this.onVisible)
    this.render()
  }

  disconnect() {
    this.stopClock()
    clearTimeout(this.revealTimer)
    document.removeEventListener("visibilitychange", this.onVisible)
    this.subscription?.unsubscribe()
  }

  // ── State ─────────────────────────────────────────────────────
  async resync() {
    try {
      const response = await fetch(this.stateUrlValue, { headers: { Accept: "application/json" }, credentials: "same-origin" })
      if (response.ok) this.apply(await response.json())
    } catch {}
  }

  apply(next) {
    if (!next || next.id !== this.state.id) return
    const before = this.state
    // An older copy (a slow fetch racing a broadcast) changes nothing.
    if (next.answers.length < before.answers.length) return
    this.state = next
    this.syncClock(next)

    if (next.race) {
      // The race grid is made when someone joins: a host who was waiting
      // needs the page again to get it.
      if (next.status === "playing" && this.amPlayer && !this.hasRaceTarget) return Turbo.visit(location.href, { action: "replace" })
      return this.render()
    }

    const answered = next.answers.length > before.answers.length && next.answers[next.answers.length - 1]
    // Only animate an answer the player could have just watched; after a
    // long absence, jump straight to where the match is now.
    if (answered && next.answers.length - before.answers.length === 1) {
      this.reveal(answered)
    } else if (!this.revealing) {
      this.render()
    }
  }

  syncClock(state) {
    this.clockOffset = state.server_now ? new Date(state.server_now).getTime() - Date.now() : 0
  }

  now() { return Date.now() + this.clockOffset }

  get isHost() { return this.meValue === this.state.host.id }
  get amPlayer() { return this.isHost || this.state.guest?.id === this.meValue }

  playerName(id) {
    const s = this.state
    if (id === this.meValue) return "You"
    return id === s.host.id ? s.host.name : s.guest?.name
  }

  // ── Screens ───────────────────────────────────────────────────
  render() {
    this.stopClock()
    const s = this.state
    if (s.status === "open") return this.renderWaiting()
    if (s.status === "playing" && !this.amPlayer) return this.renderEnded("taken")
    this.raceLook()
    if (s.status === "playing" && s.race) return this.renderRace()
    if (s.status === "playing") return this.renderTurn()
    if (s.status === "finished") return this.renderResult()
    return this.renderEnded(s.status)
  }

  renderWaiting() {
    const s = this.state
    const rematch = Boolean(s.invitee_id)
    const forMe = !s.invitee_id || s.invitee_id === this.meValue
    const view = this.screen("waiting")
    if (this.isHost) {
      this.slot(view, "title", rematch ? "Rematch offered" : "Ping sent")
      this.slot(view, "sub", rematch ? "Waiting for them to accept."
        : "Everyone online can see it, and your brethren got a notification. The first to join plays you.")
    } else {
      this.slot(view, "title", `${s.host.name} ${rematch ? "wants a rematch" : "wants a match"}`)
      this.slot(view, "sub", forMe ? "" : "This match is for someone else.")
    }
    const rules = s.race ? `${s.total} words, ${s.turn_seconds / 60} minutes, both at once` : "10 questions, taking turns"
    this.slot(view, "meta", [s.game_name, s.theme, s.difficulty, rules].filter(Boolean).join(" · "))
    this.part(view, "cancel", this.isHost)
    this.part(view, "join", !this.isHost && forMe)
    this.show(view)

    const countdown = this.stageTarget.querySelector("[data-slot=countdown]")
    const tick = () => {
      const left = Math.max(0, Math.round((new Date(s.expires_at).getTime() - this.now()) / 1000))
      countdown.textContent = left > 0 ? `open for ${Math.floor(left / 60)}:${String(left % 60).padStart(2, "0")}` : "timed out"
      if (left <= 0) {
        this.state = { ...s, status: "expired" }
        this.render()
      }
    }
    tick()
    this.clock = setInterval(tick, 1000)
  }

  renderEnded(kind) {
    const s = this.state
    const text = {
      taken: ["Someone else got there first", `${s.host.name} is playing ${s.guest?.name} right now.`, "Send your own ping"],
      expired: ["Nobody joined in time.", "Try again when more people are online, or play a solo round.", "Ping again"],
      cancelled: ["This match was cancelled.", "Try again when more people are online, or play a solo round.", "Ping again"]
    }[kind] || ["This match has ended.", "", "Ping again"]
    const view = this.screen("ended")
    this.slot(view, "title", text[0])
    this.slot(view, "sub", text[1])
    this.slot(view, "again", text[2])
    this.show(view)
  }

  board() {
    const s = this.state
    const view = this.screen("board")
    const fill = (side, player, score) => {
      const el = view.querySelector(`[data-player=${side}]`)
      el.classList.toggle("is-turn", s.status === "playing" && player && s.turn_user_id === player.id)
      el.classList.toggle("is-me", player?.id === this.meValue)
      this.slot(el, "name", player ? this.playerName(player.id) : "…")
      this.slot(el, "score", String(score))
      this.slot(el, "initial", (player?.name || "?").trim().charAt(0).toUpperCase())
      const img = el.querySelector("[data-slot=avatar]")
      if (player?.avatar) {
        img.src = player.avatar
        img.hidden = false
      }
    }
    fill("host", s.host, s.host_score)
    fill("guest", s.guest, s.guest_score)

    const dots = view.querySelector("[data-slot=dots]")
    for (let i = 0; i < s.total; i++) {
      const dot = document.createElement("li")
      const answer = s.answers.find(a => a.index === i)
      if (s.race) {
        // One dot per word, in the finder's shape: circle host, square guest.
        dot.className = `duel-dot ${answer?.user_id === s.guest?.id ? "is-guest" : "is-host"}`
        if (answer) dot.classList.add("is-right")
        dot.title = answer ? `${answer.word}: ${this.playerName(answer.user_id)}` : "Not found yet"
        dots.appendChild(dot)
        continue
      }
      dot.className = `duel-dot ${i % 2 === 0 ? "is-host" : "is-guest"}`
      if (answer) dot.classList.add(answer.correct ? "is-right" : "is-miss")
      if (!answer && s.status === "playing" && i === s.turn_index) dot.classList.add("is-now")
      dot.title = `Question ${i + 1}: ${this.playerName(i % 2 === 0 ? s.host.id : s.guest?.id)}${answer ? (answer.correct ? ", right" : ", missed") : ""}`
      dots.appendChild(dot)
    }
    return view
  }

  playCard(question, { mine, turnLabel }) {
    const s = this.state
    const view = this.screen("play")
    view.firstElementChild.dataset.game = s.game
    this.slot(view, "progress", `Question ${question.index + 1} / ${s.total}`)
    this.slot(view, "turn", turnLabel)
    view.querySelector("[data-slot=turn]").classList.toggle("is-mine", Boolean(mine))
    this.slot(view, "prompt", question.prompt)
    const list = view.querySelector("[data-slot=choices]")
    question.choices.forEach((text, i) => {
      const choice = this.screen("choice")
      const button = choice.firstElementChild
      button.dataset.choice = i
      button.disabled = !mine
      this.slot(button, "letter", String.fromCharCode(65 + i))
      this.slot(button, "text", text)
      list.appendChild(choice)
    })
    return view
  }

  renderTurn() {
    const s = this.state
    const question = s.questions.find(q => q.index === s.turn_index)
    if (!question) return
    const mine = s.turn_user_id === this.meValue
    const view = this.playCard(question, {
      mine, turnLabel: mine ? "Your turn" : `${this.playerName(s.turn_user_id)} is answering`
    })
    this.part(view, "verdict", false)
    view.firstElementChild.classList.toggle("is-mine", mine)
    const claimable = s.can_claim_user_id === this.meValue
    this.part(view, "claim", claimable)
    const opponent = this.isHost ? s.guest : s.host
    if (claimable) this.slot(view, "claim", `${opponent?.name} has missed two turns in a row and may have left.`)
    this.show(this.board(), view)

    if (mine && this.lastBuzzed !== s.turn_index) {
      this.lastBuzzed = s.turn_index
      navigator.vibrate?.(30)
    }
    // Bring the board to the top once, when play starts, so the choices are
    // on screen on a phone.
    if (!this.scrolled) {
      this.scrolled = true
      this.element.scrollIntoView({ block: "start", behavior: "smooth" })
    }
    this.sent = false
    this.runClock(mine)
  }

  runClock(mine) {
    const s = this.state
    const index = s.turn_index
    const deadline = new Date(s.turn_deadline).getTime()
    const total = s.turn_seconds * 1000
    const bar = this.stageTarget.querySelector("[data-slot=bar]")
    const seconds = this.stageTarget.querySelector("[data-slot=seconds]")
    const tick = () => {
      const left = deadline - this.now()
      bar.style.width = `${Math.max(0, Math.min(100, (left / total) * 100))}%`
      bar.parentElement.classList.toggle("is-low", left > 0 && left <= WARN_MS)
      seconds.textContent = left > 0 ? `${Math.ceil(Math.min(left, total) / 1000)}s` : (mine ? "Time's up" : "Waiting…")
      if (left <= 0 && mine) this.send(index, null, true)
      if (left <= -OTHER_TIMEOUT_MS && !mine) this.send(index, null, true)
    }
    tick()
    this.clock = setInterval(tick, 200)
  }

  pick(event) {
    const button = event.currentTarget
    this.stageTarget.querySelectorAll(".duel-choice").forEach(b => { b.disabled = true })
    button.classList.add("is-picked")
    this.send(this.state.turn_index, Number(button.dataset.choice), false)
  }

  async send(index, choice, timeout) {
    if (this.sent) return
    this.sent = true
    try {
      const payload = await this.post(this.answerUrlValue, { index, choice, timeout })
      if (payload.state) this.apply(payload.state)
      // Too early to close the other player's turn: try again shortly.
      if (!payload.ok) setTimeout(() => { if (this.state.turn_index === index) this.sent = false }, 1000)
    } catch {
      this.sent = false
    }
  }

  async claim() {
    try {
      const payload = await this.post(this.claimUrlValue, {})
      if (payload.state) this.apply(payload.state)
    } catch {}
  }

  reveal(answer) {
    this.stopClock()
    clearTimeout(this.revealTimer)
    this.revealing = true
    const question = this.state.questions.find(q => q.index === answer.index)
    if (!question) {
      this.revealing = false
      return this.render()
    }
    const who = this.playerName(answer.user_id)
    const view = this.playCard(question, { mine: false, turnLabel: "" })
    this.part(view, "timer", false)
    this.part(view, "claim", false)
    this.part(view, "right", answer.correct)
    this.part(view, "miss", !answer.correct)
    const verdict = view.querySelector("[data-part=verdict]")
    verdict.classList.add(answer.correct ? "is-right" : "is-miss")
    this.slot(view, "verdict", answer.choice === null ? `${who} ran out of time.`
      : answer.correct ? `${who} got it right.` : `${who} missed it.`)
    this.slot(view, "reference", question.reference || "")
    view.querySelectorAll(".duel-choice").forEach((button, i) => {
      button.classList.toggle("is-correct", i === question.correct_index)
      button.classList.toggle("is-wrong", i === answer.choice && !answer.correct)
    })
    view.firstElementChild.classList.add(answer.correct ? "is-correct" : "is-wrong")
    this.show(this.board(), view)
    this.revealTimer = setTimeout(() => {
      this.revealing = false
      this.render()
    }, REVEAL_MS)
  }

  // Both players at once: a countdown to the start, then the clock.
  renderRace() {
    const s = this.state
    const view = this.screen("race")
    this.slot(view, "progress", `${s.answers.length} of ${s.total} words found`)
    this.slot(view, "hint", "Hold the first letter, then slide to the last. Or tap the first letter, then the last.")
    this.show(this.board(), view)

    const start = new Date(s.race_starts_at).getTime()
    const end = new Date(s.turn_deadline).getTime()
    const turn = this.stageTarget.querySelector("[data-slot=turn]")
    const bar = this.stageTarget.querySelector("[data-slot=bar]")
    const tick = () => {
      const now = this.now()
      const waiting = now < start
      this.raceLook(waiting)
      if (waiting) {
        turn.textContent = `Starting in ${Math.ceil((start - now) / 1000)}`
        bar.style.width = "100%"
        return
      }
      // Score, clock and grid on one phone screen, once, as the race
      // starts (after Turbo has put a newly opened page at the top).
      if (!this.scrolled) {
        this.scrolled = true
        setTimeout(() => this.element.scrollIntoView({ block: "start" }), 50)
      }
      const left = Math.max(0, end - now)
      const secs = Math.ceil(left / 1000)
      turn.textContent = left > 0 ? `${Math.floor(secs / 60)}:${String(secs % 60).padStart(2, "0")} left` : "Time's up"
      bar.style.width = `${(left / (end - start)) * 100}%`
      bar.parentElement.classList.toggle("is-low", left <= 15000)
      // Ask the server to end it; a few tries at most (the server's own job
      // ends it anyway), so a page left open never keeps asking.
      if (left <= 0 && !this.ending && (this.endTries || 0) < 5) {
        this.ending = true
        this.endTries = (this.endTries || 0) + 1
        this.post(this.answerUrlValue, { index: 0, timeout: true }).then((data) => data?.state && this.apply(data.state)).catch(() => {})
          .finally(() => { setTimeout(() => { this.ending = false }, 3000) })
      }
    }
    tick()
    this.clock = setInterval(tick, 250)
  }

  // The grid: blurred before the start, faded once the match is over.
  raceLook(waiting = false) {
    if (!this.hasRaceTarget) return
    const s = this.state
    this.raceTarget.classList.toggle("is-waiting", s.status === "playing" && waiting)
    this.raceTarget.classList.toggle("is-over", s.status !== "playing")
    this.raceTarget.hidden = s.status === "open"
  }

  renderResult() {
    const s = this.state
    const won = s.winner_id === this.meValue
    const tie = !s.winner_id
    const view = this.screen("result")
    const winner = this.playerName(s.winner_id)
    this.slot(view, "title", tie ? "It's a tie" : won ? "You won" : `${winner} won`)
    this.slot(view, "sub", [`${s.host_score} to ${s.guest_score}`, s.game_name, s.theme].filter(Boolean).join(" · "))
    this.part(view, "won", won)
    this.part(view, "tie", tie)
    this.part(view, "lost", !won && !tie)

    const rematch = this.amPlayer && s.rematch
    const offeredToMe = rematch && rematch.host_id !== this.meValue
    this.part(view, "rematch", this.amPlayer && !s.left_by_id)
    if (offeredToMe) {
      view.querySelector("[data-rematch-form]").action = `${this.duelsUrlValue}/${rematch.id}/join`
      this.slot(view, "rematch", "Accept the rematch")
    }
    const note = s.left_by_id ? `${this.playerName(s.left_by_id)} left the match.`
      : offeredToMe ? `${this.playerName(rematch.host_id)} wants a rematch.` : ""
    this.slot(view, "note", note)
    this.show(this.board(), view)
  }

  // ── Templates ─────────────────────────────────────────────────
  screen(name) {
    const template = this.templateTargets.find(t => t.dataset.screen === name)
    return template.content.cloneNode(true)
  }

  slot(root, name, text) {
    root.querySelectorAll(`[data-slot=${name}]`).forEach(el => { el.textContent = text })
  }

  part(root, name, visible) {
    root.querySelectorAll(`[data-part=${name}]`).forEach(el => { el.hidden = !visible })
  }

  show(...fragments) {
    this.stageTarget.replaceChildren(...fragments)
  }

  // ── Helpers ───────────────────────────────────────────────────
  async post(url, body) {
    const response = await fetch(url, {
      method: "POST",
      credentials: "same-origin",
      headers: { "Content-Type": "application/json", Accept: "application/json", "X-CSRF-Token": this.csrfValue },
      body: JSON.stringify(body)
    })
    return response.json()
  }

  stopClock() {
    clearInterval(this.clock)
    this.clock = null
  }
}
