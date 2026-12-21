import { Controller } from "@hotwired/stimulus"

// How far into a long read this member got, kept on this device only
// (localStorage "br:read:<post id>" = 0-100).
//   mode "page": on the breath's page, saves the furthest point scrolled
//                past in the body (finished at 95%+ clears it).
//   mode "card": on its feed card, shows a thin bar and "Continue reading"
//                when they stopped part way (between 5% and 95%).
const KEY = (id) => `br:read:${id}`

export default class extends Controller {
  static targets = ["bar", "label"]
  static values = { id: Number, mode: String }

  connect() {
    if (this.modeValue === "page") {
      this.best = this.read()
      this.onScroll = () => {
        if (this.frame) return
        this.frame = requestAnimationFrame(() => { this.frame = null; this.measure() })
      }
      window.addEventListener("scroll", this.onScroll, { passive: true })
    } else {
      this.show()
    }
  }

  disconnect() {
    if (this.onScroll) window.removeEventListener("scroll", this.onScroll)
    if (this.frame) cancelAnimationFrame(this.frame)
  }

  measure() {
    const rect = this.element.getBoundingClientRect()
    const seen = window.innerHeight - rect.top
    const pct = Math.max(0, Math.min(100, Math.round((seen / Math.max(rect.height, 1)) * 100)))
    if (pct <= this.best) return
    this.best = pct
    this.write(pct >= 95 ? null : pct)
  }

  show() {
    const pct = this.read()
    if (pct < 5 || pct >= 95) return
    if (this.hasBarTarget) this.barTarget.style.width = `${pct}%`
    if (this.hasLabelTarget) this.labelTarget.textContent = `${pct}% read`
    this.element.hidden = false
  }

  read() {
    try { return parseInt(localStorage.getItem(KEY(this.idValue)), 10) || 0 } catch (_) { return 0 }
  }

  write(pct) {
    try {
      if (pct === null) localStorage.setItem(KEY(this.idValue), "100")
      else localStorage.setItem(KEY(this.idValue), String(pct))
    } catch (_) { /* private mode: nothing kept */ }
  }
}
