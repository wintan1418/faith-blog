import { Controller } from "@hotwired/stimulus"
import { copyText } from "../copy_text"

// The live Word Hunt: a giant shared grid (110 × 110 letters).
//
// Only the part of the grid on screen is drawn, on one canvas that stays put
// while a spacer the size of the whole grid scrolls behind it, so 12,000
// letters stay smooth on a phone. Tap the first letter, then the last: the
// line is checked by the server, and a real word is painted for everyone.
// Finds arrive as hidden [data-wh-find] spans in #wh-found-feed (on load, or
// live from other members).
//
// With fit (a live match's small grid) the letters are sized so the whole
// grid fits the width, and the board is exactly as tall as the grid.
const MIN_CELL = 22
const MAX_CELL = 56
const FALLBACK_COLOR = "#3cdb9d"
const HOLD_MS = 280 // hold a letter this long to start tracing on a phone

export default class extends Controller {
  static targets = [ "scroller", "canvas", "spacer", "toast", "pos", "search", "hideFound", "guide", "share", "shareText" ]
  static values = { url: String, hunt: Number, me: String, rows: Array, guest: Boolean, joinUrl: String, inviteUrl: String, fit: Boolean }

  connect() {
    this.n = this.rowsValue.length
    this.cellSize = window.matchMedia("(max-width: 600px)").matches ? 34 : 30
    this.found = new Map() // "r,c" -> colour
    this.words = new Map() // word -> cells
    this.painted = new Set()
    this.path = []
    this.flash = new Map() // "r,c" -> until (ms)

    this.feed = document.getElementById("wh-found-feed")
    this.feed?.querySelectorAll("[data-wh-find]").forEach((el) => this.paint(el, { quiet: true }))
    this.observer = new MutationObserver((records) => records.forEach((rec) => rec.addedNodes.forEach((node) => {
      if (node.nodeType !== 1) return
      const finds = node.matches("[data-wh-find]") ? [ node ] : [ ...node.querySelectorAll("[data-wh-find]") ]
      finds.forEach((el) => this.paint(el))
    })))
    if (this.feed) this.observer.observe(this.feed, { childList: true, subtree: true })

    this.onScroll = () => this.schedule()
    this.onResize = () => { if (this.fitValue) this.layout(); else this.fitCanvas(); this.schedule() }
    this.onDown = (e) => this.pointerDown(e)
    this.onUp = (e) => this.pointerUp(e)
    this.onMove = (e) => this.pointerMove(e)
    this.onCancel = () => { this.drag = null; this.path = []; this.schedule() }
    this.onTouchStart = (e) => this.touchStart(e)
    this.onTouchMove = (e) => this.touchMove(e)
    this.onTouchEnd = (e) => this.touchEnd(e)
    this.onTouchCancel = () => { clearTimeout(this.holdTimer); this.touch = null; this.path = []; this.schedule() }
    this.onPick = (e) => this.pickCell(e.detail.r, e.detail.c)
    this.scrollerTarget.addEventListener("scroll", this.onScroll, { passive: true })
    this.scrollerTarget.addEventListener("pointerdown", this.onDown)
    this.onMouseDown = (e) => e.preventDefault() // no focus-scroll on click; pointerDown focuses without scrolling
    this.scrollerTarget.addEventListener("mousedown", this.onMouseDown)
    this.scrollerTarget.addEventListener("pointerup", this.onUp)
    this.scrollerTarget.addEventListener("pointermove", this.onMove)
    this.scrollerTarget.addEventListener("pointercancel", this.onCancel)
    this.scrollerTarget.addEventListener("touchstart", this.onTouchStart, { passive: true })
    this.scrollerTarget.addEventListener("touchmove", this.onTouchMove, { passive: false })
    this.scrollerTarget.addEventListener("touchend", this.onTouchEnd, { passive: false })
    this.scrollerTarget.addEventListener("touchcancel", this.onTouchCancel)
    this.element.addEventListener("word-hunt:pick", this.onPick)
    window.addEventListener("resize", this.onResize)

    this.showGuideOnce()
    this.layout()
    // Start where the action is: the middle of the grid.
    this.scrollerTarget.scrollLeft = (this.n * this.cellSize - this.scrollerTarget.clientWidth) / 2
    this.scrollerTarget.scrollTop = (this.n * this.cellSize - this.scrollerTarget.clientHeight) / 2
    this.schedule()
  }

  disconnect() {
    this.observer?.disconnect()
    this.scrollerTarget.removeEventListener("scroll", this.onScroll)
    this.scrollerTarget.removeEventListener("pointerdown", this.onDown)
    this.scrollerTarget.removeEventListener("mousedown", this.onMouseDown)
    this.scrollerTarget.removeEventListener("pointerup", this.onUp)
    this.scrollerTarget.removeEventListener("pointermove", this.onMove)
    this.scrollerTarget.removeEventListener("pointercancel", this.onCancel)
    this.scrollerTarget.removeEventListener("touchstart", this.onTouchStart)
    this.scrollerTarget.removeEventListener("touchmove", this.onTouchMove)
    this.scrollerTarget.removeEventListener("touchend", this.onTouchEnd)
    this.scrollerTarget.removeEventListener("touchcancel", this.onTouchCancel)
    this.element.removeEventListener("word-hunt:pick", this.onPick)
    window.removeEventListener("resize", this.onResize)
    cancelAnimationFrame(this.frame)
  }

  // ── Layout and drawing ────────────────────────────────────────────────

  layout() {
    if (this.fitValue) {
      const room = this.scrollerTarget.clientWidth - 20
      this.cellSize = Math.max(MIN_CELL, Math.min(MAX_CELL, Math.floor(room / this.n)))
      this.scrollerTarget.style.height = `${this.n * this.cellSize + 20}px`
    }
    const size = this.n * this.cellSize + 20
    this.spacerTarget.style.width = `${size}px`
    this.spacerTarget.style.height = `${size}px`
    this.fitCanvas()
  }

  fitCanvas() {
    const w = this.scrollerTarget.clientWidth, h = this.scrollerTarget.clientHeight
    const dpr = Math.min(window.devicePixelRatio || 1, 2)
    this.canvasTarget.width = Math.round(w * dpr)
    this.canvasTarget.height = Math.round(h * dpr)
    this.canvasTarget.style.width = `${w}px`
    this.canvasTarget.style.height = `${h}px`
    // The canvas is sticky at the top-left; pull the spacer up under it so
    // the scroll area is exactly the grid.
    this.spacerTarget.style.marginTop = `${-h}px`
    this.dpr = dpr
  }

  schedule() {
    cancelAnimationFrame(this.frame)
    this.frame = requestAnimationFrame(() => this.draw())
  }

  draw() {
    const ctx = this.canvasTarget.getContext("2d")
    const s = this.cellSize, pad = 10
    const sx = this.scrollerTarget.scrollLeft, sy = this.scrollerTarget.scrollTop
    const w = this.scrollerTarget.clientWidth, h = this.scrollerTarget.clientHeight
    const styles = getComputedStyle(this.element)
    const ink = styles.getPropertyValue("--wh-ink").trim() || "#14201b"
    const accent = styles.getPropertyValue("--wh-accent").trim() || "#0d6a4b"
    ctx.setTransform(this.dpr, 0, 0, this.dpr, 0, 0)
    ctx.clearRect(0, 0, w, h)

    const c0 = Math.max(0, Math.floor((sx - pad) / s)), c1 = Math.min(this.n - 1, Math.ceil((sx + w - pad) / s))
    const r0 = Math.max(0, Math.floor((sy - pad) / s)), r1 = Math.min(this.n - 1, Math.ceil((sy + h - pad) / s))
    const now = Date.now()
    const pathKeys = new Set(this.path.map(([ r, c ]) => `${r},${c}`))
    ctx.textAlign = "center"
    ctx.textBaseline = "middle"
    ctx.font = `700 ${Math.round(s * 0.5)}px Sora, system-ui, sans-serif`

    for (let r = r0; r <= r1; r++) {
      for (let c = c0; c <= c1; c++) {
        const key = `${r},${c}`
        const x = pad + c * s - sx, y = pad + r * s - sy
        let fill = null
        if (this.found.has(key)) fill = this.found.get(key)
        if (pathKeys.has(key)) fill = this.missUntil > now ? "#ffb3bd" : "rgba(13,106,75,.28)"
        if (this.start && this.start[0] === r && this.start[1] === c) fill = accent
        if ((this.flash.get(key) || 0) > now) fill = "#ffd23f"
        if (fill) {
          ctx.fillStyle = fill
          ctx.beginPath()
          ctx.roundRect ? ctx.roundRect(x + 1.5, y + 1.5, s - 3, s - 3, 7) : ctx.rect(x + 1.5, y + 1.5, s - 3, s - 3)
          ctx.fill()
        }
        const onFill = fill && (fill === accent)
        ctx.fillStyle = onFill ? "#ffffff" : (this.found.has(key) ? "#0b1d15" : ink)
        ctx.fillText(this.rowsValue[r][c], x + s / 2, y + s / 2 + 1)
      }
    }
    if (this.hasPosTarget) this.posTarget.textContent = `Row ${r0 + 1}–${r1 + 1} · Column ${c0 + 1}–${c1 + 1}`
    if ([ ...this.flash.values() ].some((t) => t > now) || this.missUntil > now) this.schedule()
  }

  zoomIn() { this.zoom(4) }
  zoomOut() { this.zoom(-4) }
  zoom(step) {
    const el = this.scrollerTarget
    const cx = (el.scrollLeft + el.clientWidth / 2) / this.cellSize, cy = (el.scrollTop + el.clientHeight / 2) / this.cellSize
    this.cellSize = Math.max(MIN_CELL, Math.min(MAX_CELL, this.cellSize + step))
    this.layout()
    el.scrollLeft = cx * this.cellSize - el.clientWidth / 2
    el.scrollTop = cy * this.cellSize - el.clientHeight / 2
    this.schedule()
  }

  // ── Picking ───────────────────────────────────────────────────────────

  cellAt(event) {
    const rect = this.scrollerTarget.getBoundingClientRect()
    const x = event.clientX - rect.left + this.scrollerTarget.scrollLeft - 10
    const y = event.clientY - rect.top + this.scrollerTarget.scrollTop - 10
    const r = Math.floor(y / this.cellSize), c = Math.floor(x / this.cellSize)
    return (r >= 0 && c >= 0 && r < this.n && c < this.n) ? [ r, c ] : null
  }

  // Touch (phones): one finger scrolls the grid. Hold a letter for a moment
  // (it lights up), then slide to trace a word. Tapping the first letter and
  // then the last also works. Mouse and pen: press and drag traces at once
  // (the wheel and scrollbars move the grid).
  pointerDown(event) {
    if (event.pointerType === "touch") return
    this.down = { x: event.clientX, y: event.clientY }
    // Focus the board without the browser scrolling the page to it: a scroll
    // between the first and the last tap moved the second tap onto the wrong row.
    if (document.activeElement !== this.scrollerTarget) this.scrollerTarget.focus({ preventScroll: true })
    if (event.button > 0) return
    const cell = this.cellAt(event)
    if (!cell) return
    this.drag = { start: cell, last: cell, moved: false }
    try { this.scrollerTarget.setPointerCapture(event.pointerId) } catch (_) {}
  }

  pointerMove(event) {
    if (event.pointerType === "touch") return
    if (this.drag) {
      const cell = this.cellAt(event)
      if (!cell) return
      if (cell[0] !== this.drag.start[0] || cell[1] !== this.drag.start[1]) this.drag.moved = true
      this.drag.last = cell
      this.path = this.snap(this.drag.start, cell)
      this.edgeScroll(event)
      return this.schedule()
    }
    if (this.start && event.pointerType === "mouse") {
      const cell = this.cellAt(event)
      if (!cell) return
      this.path = this.snap(this.start, cell)
      this.schedule()
    }
  }

  pointerUp(event) {
    if (event.pointerType === "touch") return
    const drag = this.drag
    this.drag = null
    clearInterval(this.edgeTimer)
    if (drag?.moved) {
      const cells = this.path.length ? this.path : this.snap(drag.start, drag.last)
      this.start = null
      return this.submit(cells[0], cells[cells.length - 1])
    }
    if (!this.down) return
    const moved = Math.hypot(event.clientX - this.down.x, event.clientY - this.down.y)
    this.down = null
    if (moved > 10) return // a scroll, not a click
    const cell = this.cellAt(event)
    if (cell) this.pickCell(cell[0], cell[1])
  }

  touchStart(event) {
    clearTimeout(this.holdTimer)
    if (event.touches.length !== 1) { this.touch = null; return }
    const t = event.touches[0]
    const cell = this.cellAt(t)
    if (!cell) { this.touch = null; return }
    this.touch = { start: cell, x: t.clientX, y: t.clientY, tracing: false, moved: false }
    this.holdTimer = setTimeout(() => {
      if (!this.touch || this.touch.moved) return
      this.touch.tracing = true
      this.path = [ cell ]
      navigator.vibrate?.(12)
      this.schedule()
    }, HOLD_MS)
  }

  touchMove(event) {
    const tt = this.touch
    if (!tt) return
    const t = event.touches[0]
    if (tt.tracing) {
      event.preventDefault() // tracing: this finger draws, the grid stays still
      const cell = this.cellAt(t)
      if (cell) { this.path = this.snap(tt.start, cell); this.schedule() }
      this.edgeScroll(t)
      return
    }
    if (Math.hypot(t.clientX - tt.x, t.clientY - tt.y) > 8) { tt.moved = true; clearTimeout(this.holdTimer) } // a scroll
  }

  touchEnd(event) {
    clearTimeout(this.holdTimer)
    clearInterval(this.edgeTimer)
    const tt = this.touch
    this.touch = null
    if (!tt) return
    if (tt.tracing) {
      event.preventDefault()
      if (this.path.length > 1) { this.start = null; const p = this.path; return this.submit(p[0], p[p.length - 1]) }
      this.path = []
      return this.pickCell(tt.start[0], tt.start[1]) // held and let go on one letter: it's the first tap
    }
    if (!tt.moved) { event.preventDefault(); this.pickCell(tt.start[0], tt.start[1]) }
  }

  // While tracing near the edge of the board, scroll it along.
  edgeScroll(event) {
    const el = this.scrollerTarget, rect = el.getBoundingClientRect(), edge = 36
    const dx = event.clientX < rect.left + edge ? -1 : event.clientX > rect.right - edge ? 1 : 0
    const dy = event.clientY < rect.top + edge ? -1 : event.clientY > rect.bottom - edge ? 1 : 0
    clearInterval(this.edgeTimer)
    if (dx || dy) this.edgeTimer = setInterval(() => { el.scrollLeft += dx * 12; el.scrollTop += dy * 12 }, 30)
  }

  // A forgiving straight line: snap the drag to the nearest of the 8 directions.
  snap(a, b) {
    const dr = b[0] - a[0], dc = b[1] - a[1]
    const steps = Math.max(Math.abs(dr), Math.abs(dc))
    if (!steps) return [ a ]
    const oct = Math.round(Math.atan2(dr, dc) / (Math.PI / 4))
    const sr = Math.round(Math.sin(oct * Math.PI / 4)), sc = Math.round(Math.cos(oct * Math.PI / 4))
    return Array.from({ length: steps + 1 }, (_, i) => [ a[0] + sr * i, a[1] + sc * i ])
      .filter(([ r, c ]) => r >= 0 && c >= 0 && r < this.n && c < this.n)
  }

  line(a, b) {
    const dr = b[0] - a[0], dc = b[1] - a[1]
    if (!(dr === 0 || dc === 0 || Math.abs(dr) === Math.abs(dc))) return null
    const steps = Math.max(Math.abs(dr), Math.abs(dc))
    const sr = Math.sign(dr), sc = Math.sign(dc)
    return Array.from({ length: steps + 1 }, (_, i) => [ a[0] + sr * i, a[1] + sc * i ])
  }

  pickCell(r, c) {
    if (this.guestValue) return this.askToJoin()
    const here = [ Number(r), Number(c) ]
    if (!this.start) { this.start = here; this.path = []; this.say("Now tap the last letter of the word.", "news"); return this.schedule() }
    const from = this.start
    this.start = null
    if (from[0] === here[0] && from[1] === here[1]) { this.path = []; return this.schedule() }
    const cells = this.line(from, here)
    if (!cells) { this.path = []; this.schedule(); return this.say("Words go in straight lines: across, down or diagonal.", "miss") }
    this.submit(from, here)
  }

  async submit(from, to) {
    if (this.guestValue) return this.askToJoin()
    this.path = this.line(from, to) || []
    this.schedule()
    try {
      const res = await fetch(this.urlValue, {
        method: "POST",
        headers: { "Content-Type": "application/json", Accept: "application/json",
                   "X-CSRF-Token": document.querySelector("meta[name=csrf-token]")?.content || "" },
        credentials: "same-origin",
        body: JSON.stringify({ hunt_id: this.huntValue, from, to })
      })
      const data = await res.json().catch(() => ({}))
      this.say(data.message || (res.ok ? "" : "Couldn't check that one. Try again."), data.ok ? "hit" : "miss")
      if (data.ok) this.offerShare(data.word)
      else this.missUntil = Date.now() + 600
    } catch (_) {
      this.say("You're offline. Try again in a moment.", "miss")
    } finally {
      setTimeout(() => { this.path = []; this.schedule() }, 650)
      this.schedule()
    }
  }

  // ── Guide, sharing, inviting ──────────────────────────────────────────

  // The full guide opens the first time on bigger screens; on phones the
  // one-line hint above the board does that job, so the grid comes first.
  // The first word group opens on bigger screens only, for the same reason.
  showGuideOnce() {
    const phone = window.matchMedia("(max-width: 700px)").matches
    this.element.querySelectorAll("[data-wh-first='true']").forEach((d) => { d.open = !phone })
    if (!this.hasGuideTarget) return
    let seen = false
    try { seen = localStorage.getItem("brethreign:word-hunt-guide") === "1" } catch (_) {}
    this.guideTarget.open = !seen && !phone
  }
  guideToggled() {
    if (this.hasGuideTarget && !this.guideTarget.open) { try { localStorage.setItem("brethreign:word-hunt-guide", "1") } catch (_) {} }
  }
  openGuide() { if (this.hasGuideTarget) { this.guideTarget.open = true; this.guideTarget.scrollIntoView({ block: "start", behavior: "smooth" }) } }

  offerShare(word) {
    if (!this.hasShareTarget) return
    this.lastWord = word
    if (this.hasShareTextTarget) this.shareTextTarget.textContent = `You found ${word}!`
    this.shareTarget.hidden = false
  }
  closeShare() { if (this.hasShareTarget) this.shareTarget.hidden = true }

  shareToFeed() {
    const word = this.lastWord || "a word"
    const text = `I just found ${word} in the live Word Hunt on Brethreign 🔎 ${this.foundCount()} words found so far by the community. Come and find one: ${this.inviteUrlValue}`
    document.dispatchEvent(new CustomEvent("composer:prefill", { detail: { text } }))
    this.closeShare()
  }

  async invite() {
    const text = "Come play the giant live Bible Word Hunt with me on Brethreign. Every word you find gets your name on it."
    const url = this.inviteUrlValue
    try {
      const native = window.BrethreignNative
      if (typeof native?.share === "function") { native.share(`${text} ${url}`, "Word Hunt on Brethreign"); return }
      if (navigator.share) { await navigator.share({ title: "Word Hunt on Brethreign", text, url }); return }
    } catch (error) { if (error?.name === "AbortError") return }
    if (await copyText(`${text} ${url}`)) this.say("Invite link copied. Paste it anywhere!", "hit")
    else this.say("Couldn't copy here. Your invite link: " + url, "news")
  }

  foundCount() { return this.painted.size }

  askToJoin() { this.say("Join Brethreign free to play. Opening sign up…", "news"); setTimeout(() => { window.location.href = this.joinUrlValue }, 900) }

  // ── Finds ─────────────────────────────────────────────────────────────

  paint(el, { quiet = false } = {}) {
    const word = el.dataset.word
    if (!word || this.painted.has(word)) return
    this.painted.add(word)
    let cells = []
    try { cells = JSON.parse(el.dataset.cells || "[]") } catch (_) {}
    this.words.set(word, cells)
    const color = el.dataset.color || FALLBACK_COLOR
    cells.forEach(([ r, c ]) => this.found.set(`${r},${c}`, color))
    if (!quiet) {
      const until = Date.now() + 1500
      cells.forEach(([ r, c ]) => this.flash.set(`${r},${c}`, until))
      if (el.dataset.by && el.dataset.by !== this.meValue) this.say(`${el.dataset.by} found ${word}`, "news")
      this.recount(word)
    }
    this.schedule()
  }

  // A found word's group counter ("12 / 182") after a live find.
  recount(word) {
    requestAnimationFrame(() => {
      const li = document.getElementById(`wh-word-${word}`)
      const list = li?.closest("[data-group]")
      if (!list) return
      const counter = this.element.querySelector(`[data-wh-group-count="${CSS.escape(list.dataset.group)}"]`)
      if (counter) counter.textContent = list.querySelectorAll(".wh-word.is-found").length
      this.filter()
    })
  }

  // Tap a found word in the list: the grid scrolls to it and it flashes.
  jump(event) {
    const word = event.currentTarget.dataset.word
    const cells = this.words.get(word)
    if (!cells?.length) return
    const [ r, c ] = cells[Math.floor(cells.length / 2)]
    const el = this.scrollerTarget
    el.scrollTo({ left: c * this.cellSize - el.clientWidth / 2, top: r * this.cellSize - el.clientHeight / 2, behavior: "smooth" })
    const until = Date.now() + 1800
    cells.forEach(([ rr, cc ]) => this.flash.set(`${rr},${cc}`, until))
    el.scrollIntoView({ block: "nearest", behavior: "smooth" })
    this.schedule()
  }

  filter() {
    const q = (this.hasSearchTarget ? this.searchTarget.value : "").trim().toUpperCase()
    const hide = this.hasHideFoundTarget && this.hideFoundTarget.checked
    this.element.querySelectorAll(".wh-word").forEach((li) => {
      const show = (!q || li.dataset.word.includes(q)) && !(hide && li.classList.contains("is-found"))
      li.hidden = !show
    })
    if (q) this.element.querySelectorAll(".wh-group").forEach((d) => { d.open = !!d.querySelector(".wh-word:not([hidden])") })
  }

  say(text, kind) {
    if (!this.hasToastTarget || !text) return
    this.toastTarget.textContent = text
    this.toastTarget.dataset.kind = kind
    this.toastTarget.hidden = false
    clearTimeout(this.toastTimer)
    this.toastTimer = setTimeout(() => { this.toastTarget.hidden = true }, 3500)
  }
}
