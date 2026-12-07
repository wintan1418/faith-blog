import { Controller } from "@hotwired/stimulus"

// The live Word Hunt: a giant shared grid (110 × 110 letters).
//
// Only the part of the grid on screen is drawn, on one canvas that stays put
// while a spacer the size of the whole grid scrolls behind it, so 12,000
// letters stay smooth on a phone. Tap the first letter, then the last: the
// line is checked by the server, and a real word is painted for everyone.
// Finds arrive as hidden [data-wh-find] spans in #wh-found-feed (on load, or
// live from other members).
const MIN_CELL = 22
const MAX_CELL = 56
const FALLBACK_COLOR = "#3cdb9d"

export default class extends Controller {
  static targets = [ "scroller", "canvas", "spacer", "toast", "pos", "search", "hideFound" ]
  static values = { url: String, hunt: Number, me: String, rows: Array }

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
    this.onResize = () => { this.fitCanvas(); this.schedule() }
    this.onDown = (e) => { this.down = { x: e.clientX, y: e.clientY, t: Date.now() } }
    this.onUp = (e) => this.tap(e)
    this.onMove = (e) => this.hover(e)
    this.onPick = (e) => this.pickCell(e.detail.r, e.detail.c)
    this.scrollerTarget.addEventListener("scroll", this.onScroll, { passive: true })
    this.scrollerTarget.addEventListener("pointerdown", this.onDown)
    this.scrollerTarget.addEventListener("pointerup", this.onUp)
    this.scrollerTarget.addEventListener("pointermove", this.onMove)
    this.element.addEventListener("word-hunt:pick", this.onPick)
    window.addEventListener("resize", this.onResize)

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
    this.scrollerTarget.removeEventListener("pointerup", this.onUp)
    this.scrollerTarget.removeEventListener("pointermove", this.onMove)
    this.element.removeEventListener("word-hunt:pick", this.onPick)
    window.removeEventListener("resize", this.onResize)
    cancelAnimationFrame(this.frame)
  }

  // ── Layout and drawing ────────────────────────────────────────────────

  layout() {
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

  tap(event) {
    if (!this.down) return
    const moved = Math.hypot(event.clientX - this.down.x, event.clientY - this.down.y)
    this.down = null
    if (moved > 10) return // that was a scroll, not a tap
    const cell = this.cellAt(event)
    if (cell) this.pickCell(cell[0], cell[1])
  }

  hover(event) {
    if (!this.start || event.pointerType !== "mouse") return
    const cell = this.cellAt(event)
    if (!cell) return
    this.path = this.line(this.start, cell) || []
    this.schedule()
  }

  line(a, b) {
    const dr = b[0] - a[0], dc = b[1] - a[1]
    if (!(dr === 0 || dc === 0 || Math.abs(dr) === Math.abs(dc))) return null
    const steps = Math.max(Math.abs(dr), Math.abs(dc))
    const sr = Math.sign(dr), sc = Math.sign(dc)
    return Array.from({ length: steps + 1 }, (_, i) => [ a[0] + sr * i, a[1] + sc * i ])
  }

  async pickCell(r, c) {
    const here = [ Number(r), Number(c) ]
    if (!this.start) { this.start = here; this.path = []; return this.schedule() }
    const from = this.start
    this.start = null
    if (from[0] === here[0] && from[1] === here[1]) { this.path = []; return this.schedule() }
    const cells = this.line(from, here)
    if (!cells) { this.path = []; this.schedule(); return this.say("Words go in straight lines: across, down or diagonal.", "miss") }
    this.path = cells
    this.schedule()
    try {
      const res = await fetch(this.urlValue, {
        method: "POST",
        headers: { "Content-Type": "application/json", Accept: "application/json",
                   "X-CSRF-Token": document.querySelector("meta[name=csrf-token]")?.content || "" },
        credentials: "same-origin",
        body: JSON.stringify({ hunt_id: this.huntValue, from, to: here })
      })
      const data = await res.json().catch(() => ({}))
      this.say(data.message || (res.ok ? "" : "Couldn't check that one. Try again."), data.ok ? "hit" : "miss")
      if (!data.ok) this.missUntil = Date.now() + 600
    } catch (_) {
      this.say("You're offline. Try again in a moment.", "miss")
    } finally {
      setTimeout(() => { this.path = []; this.schedule() }, 650)
      this.schedule()
    }
  }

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
