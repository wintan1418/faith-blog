import { Controller } from "@hotwired/stimulus"
import consumer from "../channels/consumer"

// A Fellowship game (FellowshipGame). The server owns it and sends the
// state from this player's side; this page shows it and sends the steps.
//
// - State arrives with the page, over FellowshipChannel after every change,
//   and from the JSON endpoint every 20 seconds (which is also how the page
//   checks in, so the other player can tell if it has gone) and whenever
//   the phone comes back to the app.
// - The markup lives in the page's <template data-screen> elements: a new
//   screen is cloned and filled; a change on the same screen only refills
//   it, so a half-written answer is never wiped.
// - Listen: whoever taps it asks the server for a start moment, and both
//   phones begin the read-aloud then. BiblioRata's recording when the server
//   has it (an <audio> element, played from the passage's first verse to its
//   last, lighting each verse by its timing); otherwise the phone's own voice
//   verse by verse; with neither (the Android app), Listen is hidden.
const HEARTBEAT_MS = 20000
const TYPING_SHOWS_MS = 4500
const TYPING_SEND_MS = 2000

let cardModule
const loadCard = () => (cardModule ||= import("../share/fellowship_card").catch((error) => { cardModule = null; throw error }))

export default class extends Controller {
  static targets = ["stage", "template", "audio", "answer", "prayer", "listenButton", "wave", "shareStatus"]
  static values = { state: Object, urls: Object, csrf: String, share: Object }

  connect() {
    this.state = this.stateValue
    this.syncClock(this.state)
    this.subscription = consumer.subscriptions.create(
      { channel: "FellowshipChannel", game_id: this.state.id },
      {
        received: (data) => this.received(data),
        connected: () => this.resync()
      }
    )
    this.onVisible = () => { if (document.visibilityState === "visible") this.resync() }
    document.addEventListener("visibilitychange", this.onVisible)
    this.heartbeat = setInterval(() => this.resync(), HEARTBEAT_MS)
    this.onAudioTime = () => this.audioTick()
    this.audioTarget.addEventListener("timeupdate", this.onAudioTime)
    this.render()
  }

  disconnect() {
    clearInterval(this.heartbeat)
    clearInterval(this.clock)
    clearTimeout(this.listenTimer)
    clearTimeout(this.typingTimer)
    this.stopListening()
    this.audioTarget.removeEventListener("timeupdate", this.onAudioTime)
    document.removeEventListener("visibilitychange", this.onVisible)
    this.subscription?.unsubscribe()
  }

  // ── State ─────────────────────────────────────────────────────
  received(data) {
    if (data?.type === "state") return this.apply(data.state)
    if (data?.type === "typing") {
      this.otherTypingAt = Date.now()
      this.refresh()
      clearTimeout(this.typingTimer)
      this.typingTimer = setTimeout(() => this.refresh(), TYPING_SHOWS_MS + 100)
    }
  }

  async resync() {
    try {
      const response = await fetch(this.urlsValue.state, { headers: { Accept: "application/json" }, credentials: "same-origin" })
      if (response.ok) this.apply(await response.json())
    } catch {}
  }

  apply(next) {
    if (!next || next.id !== this.state.id) return
    if (next.version < this.state.version) return
    this.state = next
    this.syncClock(next)
    this.render()
  }

  syncClock(state) {
    this.clockOffset = state.server_now ? new Date(state.server_now).getTime() - Date.now() : 0
  }

  now() { return Date.now() + this.clockOffset }

  get me() { return this.state.me }
  get isHost() { return this.state.host.id === this.me }
  get other() {
    const s = this.state
    return (this.isHost ? (s.guest || s.invitee) : s.host) || null
  }
  get otherName() { return this.other?.first || "your partner" }

  // ── Screens ───────────────────────────────────────────────────
  screenKey() {
    const s = this.state
    if (s.status === "open") return "waiting"
    if (s.status === "finished") return "end"
    if (s.status !== "playing") return `ended:${s.status}`
    const r = s.round
    if (!r) return "ended:taken"
    if (!r.amen.done) return "pray"
    if (r.revealed) return `reveal:${r.index}`
    if (!r.read.me) return `read:${r.index}`
    return `answer:${r.index}`
  }

  render() {
    const key = this.screenKey()
    if (key === this.key) return this.refresh()

    const leaving = this.key
    this.key = key
    if (leaving?.startsWith("read:")) this.stopListening()
    clearInterval(this.clock)
    const name = key.split(":")[0]
    const view = this.screen(name)
    this.stageTarget.replaceChildren(view)
    this.enter(name)
    this.refresh()
    window.scrollTo({ top: 0 })
  }

  // Fills the screen on the stage from the state (safe to call again).
  refresh() {
    const root = this.stageTarget
    const name = (this.key || "").split(":")[0]
    this.fillFaces(root)
    this.fillAway(root)
    const fill = {
      waiting: () => this.fillWaiting(root), ended: () => this.fillEnded(root), pray: () => this.fillPray(root),
      read: () => this.fillRead(root), answer: () => this.fillAnswer(root), reveal: () => this.fillReveal(root),
      end: () => this.fillEnd(root)
    }[name]
    fill?.()
  }

  // Once, when a screen opens.
  enter(name) {
    const r = this.state.round
    if (name === "read") this.buildVerses()
    if (name === "answer") {
      const box = this.answerTarget
      box.value = r.my_answer || localStorage.getItem(this.draftKey()) || ""
      this.clock = setInterval(() => this.fillTimer(this.stageTarget), 1000)
      if (!r.locked.me && window.matchMedia("(min-width: 761px)").matches) box.focus()
    }
    if (name === "waiting") this.clock = setInterval(() => this.fillWaiting(this.stageTarget), 1000)
  }

  fillFaces(root) {
    const fillOne = (side, player) => {
      this.slot(root, `${side}-initial`, (player?.name || "+").trim().charAt(0).toUpperCase())
      root.querySelectorAll(`[data-slot=${side}-avatar]`).forEach((img) => {
        if (player?.avatar && img.getAttribute("src") !== player.avatar) {
          img.onerror = () => { img.hidden = true }
          img.onload = () => { img.hidden = false }
          img.src = player.avatar
        }
      })
    }
    const s = this.state
    fillOne("me", this.isHost ? s.host : (s.guest || s.invitee || { name: "You" }))
    fillOne("other", this.other)
    this.slot(root, "other-name", this.other?.first || "")
    const r = s.round
    if (r) this.slot(root, "round", `Round ${r.index + 1} of ${s.total}`)
  }

  fillAway(root) {
    const s = this.state
    const away = s.status === "playing" && s.other_away
    root.querySelectorAll("[data-part=away]").forEach((box) => {
      if (!away) return box.replaceChildren()
      if (box.childElementCount) return
      const view = this.screen("away")
      this.slot(view, "away", `${this.otherName} may have stepped away. You can wait, or end here and keep what you shared.`)
      box.replaceChildren(view)
    })
  }

  fillWaiting(root) {
    const s = this.state
    const left = Math.max(0, Math.round((new Date(s.expires_at).getTime() - this.now()) / 1000))
    if (this.isHost) {
      const name = s.invitee?.first
      this.slot(root, "title", name ? `Waiting on ${name}` : "Invite sent")
      this.slot(root, "sub", name ? `We let ${name} know. This opens the moment they join.`
        : "Everyone online can see it, and your brethren got a note. The first to join reads with you.")
      this.part(root, "join", false)
    } else {
      const forMe = !s.invitee || s.invitee.id === this.me
      this.slot(root, "title", forMe ? `${s.host.first} wants to read with you` : "This invite is for someone else")
      this.slot(root, "sub", forMe ? "Three passages, one question each, and no wrong answers." : "")
      this.slot(root, "join", `Join ${s.host.first}`)
      this.part(root, "join", forMe)
    }
    this.part(root, "cancel", this.isHost)
    this.slot(root, "meta", `${s.theme} · ${s.total} passages`)
    this.slot(root, "countdown", left > 0 ? `open for ${Math.floor(left / 60)}:${String(left % 60).padStart(2, "0")}` : "timed out")
    if (left <= 0) {
      this.state = { ...s, status: "expired" }
      this.render()
    }
  }

  fillEnded(root) {
    const s = this.state
    const kind = this.key.split(":")[1]
    const text = {
      taken: ["Someone else got there first", `${s.host.first} is reading with ${s.guest?.first || "someone"} right now.`],
      expired: ["Nobody joined in time", "Try again when more people are online, or invite a connection by name."],
      cancelled: ["This invite was cancelled", "Start a new one whenever you're ready."]
    }[kind] || ["This fellowship has ended", ""]
    this.slot(root, "title", text[0])
    this.slot(root, "sub", text[1])
  }

  fillPray(root) {
    const s = this.state
    const r = s.round
    this.slot(root, "round", `Round 1 of ${s.total}`)
    this.slot(root, "me-here", "You · here")
    this.slot(root, "other-here", `${this.otherName} · ${s.other_away ? "away" : "here"}`)
    const status = r.amen.me ? `You said Amen. Waiting on ${this.otherName}.`
      : r.amen.other ? `${this.otherName} said Amen. Waiting on you.` : "Say Amen when you're ready."
    this.slot(root, "status", status)
    const button = root.querySelector("[data-slot=amen]")
    button.disabled = r.amen.me
    button.textContent = r.amen.me ? `Waiting on ${this.otherName}…` : "Amen. Let's read."
  }

  // ── The passage ───────────────────────────────────────────────
  buildVerses() {
    const r = this.state.round
    const box = this.stageTarget.querySelector("[data-slot=verses]")
    const views = r.passage.verses.map((verse) => {
      const view = this.screen("verse")
      const p = view.firstElementChild
      p.dataset.n = verse.n
      this.slot(view, "n", String(verse.n))
      this.slot(view, "text", verse.text)
      return view
    })
    box.replaceChildren(...views)
  }

  fillRead(root) {
    const s = this.state
    const r = s.round
    this.slot(root, "round", `Round ${r.index + 1} of ${s.total} · Read`)
    this.slot(root, "reference", `${r.passage.reference} · KJV`)
    const status = root.querySelector("[data-slot=other-status]")
    status.textContent = r.read.other ? `${this.otherName} has read it` : `${this.otherName} is still reading`
    status.classList.toggle("is-done", r.read.other)

    const canListen = this.listenMode() !== null
    this.part(root, "listen", canListen)
    this.part(root, "listen-hint", canListen)
    this.part(root, "tap-note", canListen)
    this.slot(root, "credit", r.audio ? r.audio.credit : "")
    if (canListen && r.listen && r.listen.at !== this.listenAt) this.scheduleListen(r.listen)
    this.paintListen()
  }

  // "audio" (BiblioRata's recording), "speech" (the phone's voice) or null.
  listenMode() {
    const r = this.state.round
    if (!r?.listen_on) return null
    if (r?.audio?.url) return "audio"
    if ("speechSynthesis" in window && typeof SpeechSynthesisUtterance !== "undefined") return "speech"
    return null
  }

  // Listen button: start it for both, or pause and carry on just here.
  listen() {
    if (this.playing) return this.pauseHere()
    if (this.listenAt && this.pausedAt !== undefined) return this.playFrom(this.pausedAt)
    if (this.listenAt && this.missedStart) return this.playFrom(this.elapsed())

    this.unlockAudio()
    this.post(this.urlsValue.listen, {}).then((data) => data?.state && this.apply(data.state)).catch(() => {})
    this.listenText = "Starting…"
    this.paintListen()
  }

  // A tap counts as permission to play; the start comes a moment later.
  unlockAudio() {
    const mode = this.listenMode()
    if (mode === "audio") {
      const audio = this.audioTarget
      const url = this.state.round.audio.url
      if (audio.getAttribute("src") !== url) audio.src = url
      audio.muted = true
      audio.play().then(() => { if (!this.playing) audio.pause(); audio.muted = false }).catch(() => { audio.muted = false })
    } else if (mode === "speech") {
      window.speechSynthesis.cancel()
      window.speechSynthesis.speak(new SpeechSynthesisUtterance(""))
    }
    this.unlocked = true
  }

  scheduleListen(listen) {
    this.listenAt = listen.at
    this.pausedAt = undefined
    this.missedStart = false
    clearTimeout(this.listenTimer)
    const wait = new Date(listen.at).getTime() - this.now()
    if (-wait / 1000 > this.length()) return
    this.listenText = "Starting…"
    this.listenTimer = setTimeout(() => this.playFrom(this.elapsed()), Math.max(0, wait))
  }

  // Seconds since the shared start.
  elapsed() {
    return this.listenAt ? Math.max(0, (this.now() - new Date(this.listenAt).getTime()) / 1000) : 0
  }

  length() {
    const audio = this.state.round?.audio
    if (audio?.url) return audio.stop - audio.start
    return this.state.round.passage.verses.reduce((sum, v) => sum + this.speechSeconds(v.text), 0)
  }

  // About how long the phone's voice takes over a verse.
  speechSeconds(text) { return text.length / 14 }

  playFrom(offset) {
    const mode = this.listenMode()
    if (!mode) return
    this.stopListening(false)
    this.pausedAt = undefined
    if (mode === "audio") {
      const info = this.state.round.audio
      const audio = this.audioTarget
      if (audio.getAttribute("src") !== info.url) audio.src = info.url
      const seek = () => { try { audio.currentTime = info.start + offset } catch {} }
      if (audio.readyState >= 1) seek()
      else audio.addEventListener("loadedmetadata", seek, { once: true })
      this.playing = true
      audio.play().then(() => { this.missedStart = false }).catch(() => {
        // No tap on this phone yet: offer "Tap to listen along".
        this.playing = false
        this.missedStart = true
        this.paintListen()
      })
    } else {
      this.speakFrom(offset)
    }
    this.paintListen()
  }

  speakFrom(offset) {
    const verses = this.state.round.passage.verses
    let start = 0
    let at = 0
    while (start < verses.length - 1 && at + this.speechSeconds(verses[start].text) <= offset) {
      at += this.speechSeconds(verses[start].text)
      start += 1
    }
    const synth = window.speechSynthesis
    synth.cancel()
    const voice = synth.getVoices().find((v) => /^en(-|_)(GB|US)/i.test(v.lang))
    this.playing = true
    this.speechAt = at
    clearInterval(this.speechTick)
    this.speechTick = setInterval(() => this.paintListen(), 500)
    verses.slice(start).forEach((verse, i) => {
      const say = new SpeechSynthesisUtterance(verse.text)
      if (voice) say.voice = voice
      say.rate = 0.95
      say.onstart = () => {
        this.speechVerse = verse.n
        this.speechStartedAt = Date.now()
        this.light(verse.n)
        this.paintListen()
      }
      say.onend = () => {
        this.speechAt += this.speechSeconds(verse.text)
        if (start + i === verses.length - 1) this.finishListening()
      }
      synth.speak(say)
    })
  }

  pauseHere() {
    const mode = this.listenMode()
    if (mode === "audio") {
      const info = this.state.round.audio
      this.pausedAt = Math.max(0, this.audioTarget.currentTime - info.start)
      this.audioTarget.pause()
    } else {
      clearInterval(this.speechTick)
      this.pausedAt = this.speechAt || 0
      window.speechSynthesis?.cancel()
    }
    this.playing = false
    this.paintListen()
  }

  stopListening(clear = true) {
    clearInterval(this.speechTick)
    if (!this.audioTarget.paused) this.audioTarget.pause()
    if ("speechSynthesis" in window) window.speechSynthesis.cancel()
    this.playing = false
    if (clear) {
      clearTimeout(this.listenTimer)
      this.listenAt = null
      this.light(null)
    }
  }

  finishListening() {
    clearInterval(this.speechTick)
    this.playing = false
    this.pausedAt = undefined
    this.listenText = "Read aloud to you both · done"
    this.light(null)
    this.paintListen()
  }

  audioTick() {
    const info = this.state.round?.audio
    if (!info || !this.playing) return
    const t = this.audioTarget.currentTime
    if (t >= info.stop) {
      this.audioTarget.pause()
      return this.finishListening()
    }
    const current = [...info.verses].reverse().find((v) => t >= v.at - 0.05)
    this.light(current?.n ?? null)
    this.paintListen()
  }

  // Tap a verse: hear it again, just here.
  verse(event) {
    const mode = this.listenMode()
    if (!mode) return
    const n = Number(event.currentTarget.dataset.n)
    if (!this.listenAt) this.listenAt = new Date(this.now()).toISOString()
    if (mode === "audio") {
      const info = this.state.round.audio
      const v = info.verses.find((row) => row.n === n)
      if (v) this.playFrom(v.at - info.start)
    } else {
      const verses = this.state.round.passage.verses
      const before = verses.filter((v) => v.n < n).reduce((sum, v) => sum + this.speechSeconds(v.text), 0)
      this.playFrom(before)
    }
  }

  light(n) {
    this.stageTarget.querySelectorAll(".fl-verse").forEach((p) => {
      p.classList.toggle("is-reading", n !== null && Number(p.dataset.n) === n)
    })
  }

  paintListen() {
    const root = this.stageTarget
    const label = root.querySelector("[data-slot=listen]")
    if (!label) return
    const total = this.length()
    let done = 0
    if (this.playing && this.listenMode() === "audio") done = this.audioTarget.currentTime - this.state.round.audio.start
    else if (this.playing) done = (this.speechAt || 0) + Math.min((Date.now() - (this.speechStartedAt || Date.now())) / 1000, 30)
    else if (this.pausedAt !== undefined) done = this.pausedAt
    done = Math.max(0, Math.min(total, done))
    const time = (secs) => `${Math.floor(secs / 60)}:${String(Math.floor(secs % 60)).padStart(2, "0")}`

    let text
    if (this.missedStart) text = `${this.otherName} started it. Tap to listen along`
    else if (this.playing || this.pausedAt !== undefined) text = `Read aloud to you both · ${time(done)} of ${time(total)}`
    else text = this.listenText || "Listen together. It starts on both phones"
    label.textContent = text

    const button = root.querySelector(".fl-listen-btn")
    button?.classList.toggle("is-playing", Boolean(this.playing))
    button?.setAttribute("aria-label", this.playing ? "Pause the reading" : "Listen together")
    const bars = root.querySelectorAll(".fl-wave-bar")
    const lit = total ? Math.round((done / total) * bars.length) : 0
    bars.forEach((bar, i) => bar.classList.toggle("is-lit", i < lit))
  }

  read() {
    this.stopListening()
    this.post(this.urlsValue.read, {}).then((data) => data?.state && this.apply(data.state)).catch(() => {})
  }

  // ── The question ──────────────────────────────────────────────
  fillAnswer(root) {
    const s = this.state
    const r = s.round
    this.slot(root, "round", `Round ${r.index + 1} of ${s.total} · Answer`)
    this.slot(root, "question", r.passage.question)
    this.slot(root, "again", r.passage.verses.map((v) => `${v.n} ${v.text}`).join(" "))
    const status = r.locked.other ? `${this.otherName} locked in`
      : !r.read.other ? `${this.otherName} is still reading`
      : Date.now() - (this.otherTypingAt || 0) < TYPING_SHOWS_MS ? `${this.otherName} is writing…` : `${this.otherName} is thinking`
    this.slot(root, "other-status", status)
    if (this.hasAnswerTarget) {
      this.answerTarget.readOnly = r.locked.me
      if (r.locked.me && r.my_answer) this.answerTarget.value = r.my_answer
    }
    this.countWords()
    this.part(root, "lock", !r.locked.me)
    this.part(root, "locked", r.locked.me)
    this.slot(root, "locked", `Locked in. Waiting on ${this.otherName}.`)
    this.fillTimer(root)
  }

  // A soft clock: it counts down from two minutes, then just says take your time.
  fillTimer(root) {
    const s = this.state
    const r = s.round
    const timer = root.querySelector("[data-slot=timer]")
    if (!timer || !r) return
    if (r.locked.me) {
      timer.textContent = "Locked"
      return
    }
    const started = r.read.me_at ? new Date(r.read.me_at).getTime() : this.now()
    const left = Math.round((started + s.answer_seconds * 1000 - this.now()) / 1000)
    timer.textContent = left > 0 ? `${Math.floor(left / 60)}:${String(left % 60).padStart(2, "0")}` : "Take your time"
    timer.classList.toggle("is-over", left <= 0)
  }

  typing() {
    if (!this.hasAnswerTarget) return
    localStorage.setItem(this.draftKey(), this.answerTarget.value)
    this.countWords()
    if (Date.now() - (this.typingSentAt || 0) > TYPING_SEND_MS) {
      this.typingSentAt = Date.now()
      this.subscription?.perform("typing")
    }
  }

  countWords() {
    if (!this.hasAnswerTarget) return
    const words = this.answerTarget.value.trim().split(/\s+/).filter(Boolean).length
    this.slot(this.stageTarget, "words", `${words} ${words === 1 ? "word" : "words"}`)
  }

  draftKey() { return `fellowship:${this.state.id}:${this.state.round?.index}` }

  async lock() {
    const text = this.answerTarget.value.trim()
    if (!text) {
      this.answerTarget.focus()
      this.answerTarget.classList.add("is-empty")
      setTimeout(() => this.answerTarget.classList.remove("is-empty"), 900)
      return
    }
    try {
      const data = await this.post(this.urlsValue.answer, { text })
      if (data?.ok) localStorage.removeItem(this.draftKey())
      if (data?.state) this.apply(data.state)
    } catch {}
  }

  // ── What you each saw ─────────────────────────────────────────
  fillReveal(root) {
    const s = this.state
    const r = s.round
    const v = r.reveal
    this.slot(root, "round", `Round ${r.index + 1} of ${s.total} · Reveal`)
    this.slot(root, "badge", v.shared ? "You both saw it" : "New eyes")
    root.querySelector("[data-slot=badge]").classList.toggle("is-new", !v.shared)
    this.slot(root, "headline", v.phrase ? `${v.phrase}.` : "Two answers.")
    this.slot(root, "headline2", v.phrase ? "Two ways in." : "One passage.")
    this.marks(root.querySelector("[data-slot=mine]"), v.mine, { both: "is-me" })
    this.marks(root.querySelector("[data-slot=theirs]"), v.theirs, { both: "is-other" })
    this.slot(root, "key-reference", `The text · ${r.passage.key_reference}`)
    const key = root.querySelector("[data-slot=key-text]")
    this.marks(key, v.verse, { both: "is-both", me: "is-me", other: "is-other" })
    key.prepend('"')
    key.append('"')

    root.querySelector("[data-slot=react-label]").setAttribute("aria-label", `React to ${this.otherName}`)
    root.querySelectorAll(".fl-react").forEach((b) => {
      const on = b.dataset.reaction === v.my_reaction
      b.classList.toggle("is-on", on)
      b.setAttribute("aria-pressed", String(on))
    })
    const said = {
      amen: `${this.otherName} said Amen to yours.`,
      unseen: `${this.otherName} hadn't seen that before.`,
      more: `${this.otherName} would love you to say more. Tell them in a message.`
    }[v.their_reaction] || ""
    const ready = r.next.other && !r.next.me ? `${this.otherName} is ready for the next one.` : ""
    this.slot(root, "their-reaction", [said, ready].filter(Boolean).join(" "))

    const last = r.index + 1 >= s.total
    this.slot(root, "next", last ? "See our card" : `Next passage · ${r.index + 2} of ${s.total}`)
    this.part(root, "next", !r.next.me)
    this.part(root, "waiting-next", r.next.me)
    this.slot(root, "waiting-next", `Waiting on ${this.otherName}…`)
  }

  // Text pieces from the server, [[text, mark], ...], as text and <mark>s.
  marks(el, pieces, classes) {
    el.replaceChildren(...pieces.map(([text, mark]) => {
      if (!mark || !classes[mark]) return document.createTextNode(text)
      const m = document.createElement("mark")
      m.className = `fl-mark ${classes[mark]}`
      m.textContent = text
      return m
    }))
  }

  react(event) {
    const reaction = event.currentTarget.dataset.reaction
    this.post(this.urlsValue.react, { reaction }).then((data) => data?.state && this.apply(data.state)).catch(() => {})
  }

  next() {
    this.post(this.urlsValue.next, {}).then((data) => data?.state && this.apply(data.state)).catch(() => {})
  }

  // ── The card ──────────────────────────────────────────────────
  fillEnd(root) {
    const s = this.state
    const sum = s.summary
    const n = sum.rows.length
    const name = this.otherName
    this.slot(root, "done", `${n} of ${s.total} · Done`)
    this.slot(root, "left", s.left_by_id ? (s.left_by_id === this.me ? "You left early. Here's what you shared." : `${name} had to go. Here's what you shared.`) : "")
    this.slot(root, "date", `Fellowship · ${sum.date}`)
    this.slot(root, "count", n ? `${n} ${n === 1 ? "passage" : "passages"}.` : "Next time.")
    const rows = root.querySelector("[data-slot=rows]")
    rows.replaceChildren(...sum.rows.map((row) => {
      const view = this.screen("card-row")
      this.slot(view, "ref", row.reference)
      this.slot(view, "line", row.takeaway)
      return view
    }))
    this.slot(root, "stats", this.stats())

    this.slot(root, "their-request", sum.their_prayer
      ? `${name} asked: "${sum.their_prayer}" Tap to tell ${name} you prayed.`
      : `Pray for ${name} now, then tap to let them know.`)
    this.part(root, "their-request", !sum.i_prayed)
    this.slot(root, "prayed-button", `I prayed for ${name}`)
    this.part(root, "prayed-button", !sum.i_prayed && Boolean(s.guest))
    this.slot(root, "prayed-done", `You prayed for ${name}. We let them know.`)
    this.part(root, "prayed-done", sum.i_prayed)
    this.slot(root, "they-prayed", `${name} prayed for you.`)
    this.part(root, "they-prayed", sum.they_prayed)
    this.part(root, "request-form", !sum.my_prayer && Boolean(s.guest))
    if (this.hasPrayerTarget) this.prayerTarget.placeholder = `Something ${name} can pray for you about`
    this.slot(root, "my-request", sum.my_prayer ? `You asked ${name} to pray: "${sum.my_prayer}"` : "")
    this.part(root, "my-request", Boolean(sum.my_prayer))

    const form = root.querySelector("[data-again-form]")
    const offered = s.rematch && s.rematch.host_id !== this.me
    if (offered) form.action = `${this.urlsValue.games}/${s.rematch.id}/join`
    this.slot(root, "again", offered ? `Join ${name} again` : `Again with ${name}`)
    form.hidden = !s.guest
  }

  stats() {
    const sum = this.state.summary
    return [`${sum.same_heart} same heart`, `${sum.new_eyes} new eyes`, "brethreign.com"].join(" · ")
  }

  async prayer(event) {
    event.preventDefault()
    const text = this.prayerTarget.value.trim()
    if (!text) return this.prayerTarget.focus()
    try {
      const data = await this.post(this.urlsValue.prayer, { text })
      if (data?.state) this.apply(data.state)
    } catch {}
  }

  prayed() {
    this.post(this.urlsValue.prayed, {}).then((data) => data?.state && this.apply(data.state)).catch(() => {})
  }

  async share() {
    const s = this.state
    const sum = s.summary
    const link = this.shareValue.link
    const text = `${this.otherName} and I read ${sum.rows.length} ${sum.rows.length === 1 ? "passage" : "passages"} together on Brethreign and shared what we each saw. Read one with me: ${link}`
    const me = this.isHost ? s.host : s.guest
    let canvas
    try {
      const { renderFellowshipCard, loadCardFonts } = await loadCard()
      await loadCardFonts()
      canvas = renderFellowshipCard({
        date: sum.date, me: (me?.name || "Y").charAt(0).toUpperCase(), other: (this.other?.name || "+").charAt(0).toUpperCase(),
        count: sum.rows.length ? `${sum.rows.length} ${sum.rows.length === 1 ? "passage" : "passages"}.` : "Next time.",
        rows: sum.rows, stats: this.stats()
      })
    } catch {
      return this.copyText(text, "Couldn't draw the card here, so we copied the words and link instead.")
    }
    this.lastCard = canvas
    try {
      if (window.BrethreignNative?.shareImage) return window.BrethreignNative.shareImage(canvas.toDataURL("image/png"), text)
      const blob = await new Promise((resolve, reject) => canvas.toBlob((b) => (b ? resolve(b) : reject(new Error("no image"))), "image/png"))
      const file = new File([blob], "fellowship.png", { type: "image/png" })
      if (navigator.share && navigator.canShare?.({ files: [file] })) {
        await navigator.share({ files: [file], text, title: "Fellowship" })
        return this.say("Shared. Thank you.")
      }
      const url = URL.createObjectURL(file)
      const a = document.createElement("a")
      a.href = url
      a.download = file.name
      document.body.append(a)
      a.click()
      a.remove()
      setTimeout(() => URL.revokeObjectURL(url), 4000)
      await this.copyText(text, "Card saved to your downloads, and the words are copied. Post them together.")
    } catch (error) {
      if (error?.name !== "AbortError") this.say("Couldn't open the share sheet here. Try again in a moment.")
    }
  }

  async copyText(value, message) {
    try {
      if (window.BrethreignNative?.copy) window.BrethreignNative.copy(value)
      else await navigator.clipboard.writeText(value)
      this.say(message)
    } catch {
      this.say(`Copy this: ${value}`)
    }
  }

  say(message) {
    if (!this.hasShareStatusTarget) return
    this.shareStatusTarget.textContent = message
    this.shareStatusTarget.hidden = false
  }

  // ── Steps ─────────────────────────────────────────────────────
  amen() {
    this.post(this.urlsValue.amen, {}).then((data) => data?.state && this.apply(data.state)).catch(() => {})
  }

  leave() {
    if (!window.confirm(`Leave this fellowship? ${this.otherName} will see you had to go.`)) return
    this.endHere()
  }

  endHere() {
    this.post(this.urlsValue.leave, {}).then((data) => data?.state && this.apply(data.state)).catch(() => {})
  }

  // ── Templates ─────────────────────────────────────────────────
  screen(name) {
    const template = this.templateTargets.find((t) => t.dataset.screen === name)
    return template.content.cloneNode(true)
  }

  slot(root, name, text) {
    root.querySelectorAll(`[data-slot=${name}]`).forEach((el) => { el.textContent = text })
  }

  part(root, name, visible) {
    root.querySelectorAll(`[data-part=${name}]`).forEach((el) => { el.hidden = !visible })
  }

  async post(url, body) {
    const response = await fetch(url, {
      method: "POST",
      credentials: "same-origin",
      headers: { "Content-Type": "application/json", Accept: "application/json", "X-CSRF-Token": this.csrfValue },
      body: JSON.stringify(body)
    })
    return response.json()
  }
}
