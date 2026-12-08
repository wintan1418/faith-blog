import { Controller } from "@hotwired/stimulus"

// Counts which breaths a reader actually saw. A card counts once it has been
// at least half on screen for a second. Seen ids are sent in small batches
// (every few seconds, and when the page is hidden or left) to POST
// /impressions; the server counts each viewer once per breath per day.
// Watches the whole page, including cards added later by infinite scroll.
const SEEN_AFTER_MS = 1000
const FLUSH_EVERY_MS = 5000

export default class extends Controller {
  static values = { url: String }

  connect() {
    if (!("IntersectionObserver" in window)) return
    this.timers = new Map()
    this.sent = new Set()
    this.queue = new Set()
    this.observer = new IntersectionObserver((entries) => entries.forEach((e) => this.change(e)), { threshold: [ 0, 0.5 ] })
    this.watchAll(document)
    this.mutations = new MutationObserver((records) => records.forEach((r) => r.addedNodes.forEach((n) => n.nodeType === 1 && this.watchAll(n))))
    this.mutations.observe(document.body, { childList: true, subtree: true })
    this.interval = setInterval(() => this.flush(), FLUSH_EVERY_MS)
    this.onHide = () => { if (document.visibilityState === "hidden") this.flush() }
    document.addEventListener("visibilitychange", this.onHide)
    this.onLeave = () => this.flush()
    window.addEventListener("pagehide", this.onLeave)
    document.addEventListener("turbo:before-visit", this.onLeave)
  }

  disconnect() {
    this.flush()
    this.observer?.disconnect()
    this.mutations?.disconnect()
    clearInterval(this.interval)
    this.timers?.forEach((t) => clearTimeout(t))
    document.removeEventListener("visibilitychange", this.onHide)
    window.removeEventListener("pagehide", this.onLeave)
    document.removeEventListener("turbo:before-visit", this.onLeave)
  }

  watchAll(root) {
    const cards = root.matches?.("[data-impression-id]") ? [ root ] : root.querySelectorAll?.("[data-impression-id]") || []
    cards.forEach((el) => { if (!this.sent.has(el.dataset.impressionId)) this.observer.observe(el) })
  }

  change(entry) {
    const id = entry.target.dataset.impressionId
    if (!id || this.sent.has(id)) return
    if (entry.isIntersecting && entry.intersectionRatio >= 0.5) {
      if (!this.timers.has(id)) this.timers.set(id, setTimeout(() => this.seen(entry.target, id), SEEN_AFTER_MS))
    } else {
      clearTimeout(this.timers.get(id))
      this.timers.delete(id)
    }
  }

  seen(el, id) {
    this.timers.delete(id)
    this.sent.add(id)
    this.queue.add(id)
    this.observer.unobserve(el)
  }

  flush() {
    if (!this.queue?.size || !this.urlValue) return
    const ids = [ ...this.queue ]
    this.queue.clear()
    const token = document.querySelector("meta[name=csrf-token]")?.content || ""
    try {
      fetch(this.urlValue, {
        method: "POST",
        keepalive: true,
        credentials: "same-origin",
        headers: { "Content-Type": "application/json", "X-CSRF-Token": token, Accept: "application/json" },
        body: JSON.stringify({ ids })
      }).catch(() => {})
    } catch (_) { /* counting must never break the page */ }
  }
}
