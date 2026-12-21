import { Controller } from "@hotwired/stimulus"

// Thin time labels between breaths in the feed ("This morning", "Yesterday",
// "Earlier this week"), worked out in the member's own time zone from each
// card's data-feed-at. Runs again when infinite scroll adds a page, and
// starts over after the "You're all caught up" line (fresh breaths above it
// keep their own order).
export default class extends Controller {
  connect() {
    this.label()
    this.observer = new MutationObserver(() => this.schedule())
    this.observer.observe(this.element, { childList: true })
  }

  disconnect() {
    if (this.observer) this.observer.disconnect()
    clearTimeout(this.timer)
  }

  schedule() {
    clearTimeout(this.timer)
    this.timer = setTimeout(() => this.label(), 50)
  }

  label() {
    if (this.observer) this.observer.disconnect()
    this.element.querySelectorAll(":scope > .fu-time").forEach((el) => el.remove())
    let previous = null
    for (const child of Array.from(this.element.children)) {
      if (child.classList.contains("fu-caught")) { previous = null; continue }
      const at = parseInt(child.dataset.feedAt, 10)
      if (!at) continue
      const bucket = this.bucket(new Date(at))
      if (bucket.key !== previous) {
        child.before(this.divider(bucket))
        previous = bucket.key
      }
    }
    if (this.observer) this.observer.observe(this.element, { childList: true })
  }

  bucket(date) {
    const now = new Date()
    const startOfDay = (d) => new Date(d.getFullYear(), d.getMonth(), d.getDate()).getTime()
    const days = Math.round((startOfDay(now) - startOfDay(date)) / 86400000)
    if (days <= 0) {
      const hour = date.getHours()
      if (hour < 12) return { key: "morning", text: "This morning", mark: "☀︎" }
      if (hour < 17) return { key: "afternoon", text: "This afternoon" }
      return { key: "evening", text: "This evening" }
    }
    if (days === 1) return { key: "yesterday", text: "Yesterday" }
    if (days < 7) return { key: "week", text: "Earlier this week" }
    if (days < 31) return { key: "month", text: "Earlier this month" }
    return { key: "older", text: "A while back" }
  }

  divider({ key, text, mark }) {
    const el = document.createElement("div")
    el.className = "fu-time"
    el.dataset.bucket = key
    el.setAttribute("role", "separator")
    el.setAttribute("aria-label", text)
    const label = document.createElement("span")
    label.className = "fu-time-label"
    label.textContent = mark ? `${mark} ${text}` : text
    el.append(label)
    return el
  }
}
