import { Controller } from "@hotwired/stimulus"
import { seenIds } from "../status_seen"

// Inbox status row. Each time it appears (a fresh load, Turbo's cached copy
// when you come back from the viewer, or a back/forward visit) it greys each
// ring segment you've now watched, fades people you've seen all of, and
// re-sorts: unseen first (close friends, then newest), then seen, the same
// order the server uses. Rings only animate while the row is on screen.
export default class extends Controller {
  static targets = [ "author", "mine", "fresh" ]

  connect() {
    this.refresh()
    this.onShow = () => this.refresh()
    document.addEventListener("turbo:load", this.onShow)
    window.addEventListener("pageshow", this.onShow)
    if ("IntersectionObserver" in window) {
      this.observer = new IntersectionObserver(([ entry ]) => this.element.classList.toggle("is-offscreen", !entry.isIntersecting))
      this.observer.observe(this.element)
    }
  }

  disconnect() {
    document.removeEventListener("turbo:load", this.onShow)
    window.removeEventListener("pageshow", this.onShow)
    this.observer?.disconnect()
  }

  refresh() {
    const seen = seenIds()
    this.element.querySelectorAll(".st-seg.is-unseen").forEach(seg => {
      if (seen.has(Number(seg.dataset.statusId))) { seg.classList.remove("is-unseen"); seg.classList.add("is-seen") }
    })
    const all = (el) => (el.dataset.statusIds || "").split(" ").filter(Boolean).every(id => seen.has(Number(id)))

    if (this.hasMineTarget && all(this.mineTarget)) {
      this.mineTarget.classList.remove("is-unseen")
      this.mineTarget.classList.add("is-seen")
    }

    this.authorTargets.forEach(item => {
      if (item.dataset.unseen === "true" && all(item)) {
        item.dataset.unseen = "false"
        const ring = item.querySelector(".st-ring")
        ring?.classList.remove("is-unseen")
        ring?.classList.add("is-seen")
      }
    })

    const fresh = this.authorTargets.filter(item => item.dataset.unseen === "true").length
    if (this.hasFreshTarget) {
      this.freshTarget.textContent = `${fresh} new`
      this.freshTarget.hidden = fresh === 0
    }

    const rank = (el) => el.dataset.unseen === "true" ? (el.dataset.close === "true" ? 0 : 1) : 2
    const sorted = [ ...this.authorTargets ].sort((a, b) => rank(a) - rank(b) || Number(b.dataset.latest) - Number(a.dataset.latest))
    const row = this.authorTargets[0]?.parentElement
    if (!row) return
    const changed = sorted.some((el, i) => el !== this.authorTargets[i])
    if (changed) sorted.forEach(el => row.append(el)) // keeps "Your status" first; the hint card isn't shown when there are authors
  }
}
