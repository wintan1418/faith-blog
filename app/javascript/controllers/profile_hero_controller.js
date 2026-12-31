import { Controller } from "@hotwired/stimulus"

// Profile page behaviour:
//   1. Count-up stats: numbers rise from 0 with an ease-out curve.
//   2. Pinned tabs: --pa-tabs-top is the height of the site's top bar, so the
//      glass tab bar sticks right under it (the apps have no top bar: 0).
// Respects prefers-reduced-motion.
export default class extends Controller {
  static targets = ["count"]

  connect() {
    this.reduced = window.matchMedia("(prefers-reduced-motion: reduce)").matches
    this.countUp()
    this.pinTabs = this.pinTabs.bind(this)
    this.pinTabs()
    window.addEventListener("resize", this.pinTabs)
  }

  disconnect() {
    window.removeEventListener("resize", this.pinTabs)
  }

  countUp() {
    this.countTargets.forEach(el => {
      const value = parseInt(el.dataset.count, 10)
      if (isNaN(value)) return
      if (this.reduced || value === 0) { el.textContent = this.format(value); return }

      const duration = 1500
      const start = performance.now()
      const tick = now => {
        const t = Math.min((now - start) / duration, 1)
        const eased = 1 - Math.pow(1 - t, 3)
        el.textContent = this.format(Math.round(value * eased))
        if (t < 1) requestAnimationFrame(tick)
      }
      requestAnimationFrame(tick)
    })
  }

  format(n) {
    if (n >= 1_000_000) return (n / 1_000_000).toFixed(1).replace(/\.0$/, "") + "m"
    if (n >= 1_000) return (n / 1_000).toFixed(1).replace(/\.0$/, "") + "k"
    return String(n)
  }

  pinTabs() {
    const bar = document.querySelector("nav.fc-topbar")
    const pinned = bar && [ "sticky", "fixed" ].includes(getComputedStyle(bar).position)
    const height = pinned ? Math.max(0, bar.getBoundingClientRect().bottom) : 0
    this.element.style.setProperty("--pa-tabs-top", `${Math.round(height)}px`)
  }
}
