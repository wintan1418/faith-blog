import { Controller } from "@hotwired/stimulus"

// The live Word Hunt grid. Tap the first letter, then the last: the line
// between them is sent to the server, and a real word is painted for
// everyone (finds arrive as hidden [data-wh-find] spans in #wh-found-feed,
// from this page or a live broadcast).
export default class extends Controller {
  static targets = [ "board", "toast", "scroller" ]
  static values = { url: String, hunt: Number, me: String }

  connect() {
    this.painted = new Set()
    this.feed = document.getElementById("wh-found-feed")
    this.feed?.querySelectorAll("[data-wh-find]").forEach((el) => this.paint(el, { quiet: true }))
    this.observer = new MutationObserver((records) => {
      records.forEach((rec) => rec.addedNodes.forEach((node) => {
        if (node.nodeType !== 1) return
        const finds = node.matches("[data-wh-find]") ? [ node ] : [ ...node.querySelectorAll("[data-wh-find]") ]
        finds.forEach((el) => this.paint(el))
      }))
    })
    if (this.feed) this.observer.observe(this.feed, { childList: true, subtree: true })
    this.onOver = (e) => this.preview(e)
    this.boardTarget.addEventListener("pointerover", this.onOver)
  }

  disconnect() {
    this.observer?.disconnect()
    this.boardTarget.removeEventListener("pointerover", this.onOver)
  }

  cell(r, c) { return this.boardTarget.querySelector(`[data-r="${r}"][data-c="${c}"]`) }
  pos(el) { return [ Number(el.dataset.r), Number(el.dataset.c) ] }

  // Cells on the straight line between two cells (row, column or diagonal), or null.
  line(a, b) {
    const dr = b[0] - a[0], dc = b[1] - a[1]
    if (!(dr === 0 || dc === 0 || Math.abs(dr) === Math.abs(dc))) return null
    const steps = Math.max(Math.abs(dr), Math.abs(dc))
    const sr = Math.sign(dr), sc = Math.sign(dc)
    return Array.from({ length: steps + 1 }, (_, i) => [ a[0] + sr * i, a[1] + sc * i ])
  }

  clearPath() { this.boardTarget.querySelectorAll(".is-path, .is-start").forEach((el) => el.classList.remove("is-path", "is-start")) }

  preview(event) {
    if (!this.start) return
    const el = event.target.closest(".wh-cell")
    if (!el) return
    this.boardTarget.querySelectorAll(".is-path").forEach((c) => c.classList.remove("is-path"))
    const cells = this.line(this.start, this.pos(el))
    cells?.forEach(([ r, c ]) => this.cell(r, c)?.classList.add("is-path"))
  }

  async pick(event) {
    const el = event.currentTarget
    const here = this.pos(el)
    if (!this.start) {
      this.start = here
      el.classList.add("is-start")
      return
    }
    const from = this.start
    this.start = null
    if (from[0] === here[0] && from[1] === here[1]) return this.clearPath()
    const cells = this.line(from, here)
    if (!cells) { this.clearPath(); return this.say("Words go in straight lines: across, down or diagonal.", "miss") }
    cells.forEach(([ r, c ]) => this.cell(r, c)?.classList.add("is-path"))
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
      if (!data.ok) this.shake(cells)
    } catch (_) {
      this.say("You're offline. Try again in a moment.", "miss")
    } finally {
      setTimeout(() => this.clearPath(), data_ok_delay)
    }
  }

  shake(cells) {
    cells.forEach(([ r, c ]) => {
      const el = this.cell(r, c)
      el?.classList.add("is-miss")
      setTimeout(() => el?.classList.remove("is-miss"), 600)
    })
  }

  paint(el, { quiet = false } = {}) {
    const word = el.dataset.word
    if (!word || this.painted.has(word)) return
    this.painted.add(word)
    let cells = []
    try { cells = JSON.parse(el.dataset.cells || "[]") } catch (_) {}
    cells.forEach(([ r, c ]) => {
      const cellEl = this.cell(r, c)
      if (!cellEl) return
      cellEl.classList.add("is-found")
      cellEl.style.setProperty("--fc", el.dataset.color)
      if (!quiet) { cellEl.classList.add("is-new"); setTimeout(() => cellEl.classList.remove("is-new"), 1600) }
    })
    if (!quiet && el.dataset.by && el.dataset.by !== this.meValue) this.say(`${el.dataset.by} found ${word}`, "news")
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

const data_ok_delay = 350
