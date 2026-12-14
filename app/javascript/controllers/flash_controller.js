import { Controller } from "@hotwired/stimulus"

// The pop-up messages after an action ("Request sent to Ada"). Whatever sent
// them (a page load, a Turbo stream, another controller), they arrive here as
// one sentence or several, and this makes them easy to take in:
//   - the first sentence is the headline, anything after it a quieter line
//     underneath, instead of one long run of bold text;
//   - they stay for as long as they take to read (errors a little longer),
//     and wait while a finger or the pointer is on them;
//   - a flick sideways, or the ×, puts them away.
const DASH = /^(.{4,40}?)\s+[—–]\s+(\S.*)$/s          // "Draft saved — pick it back up under Drafts"
const SENTENCE_END = /^(.{6,90}?[.!?])\s+(\S.*)$/s

export default class extends Controller {
  static targets = ["message"]

  connect() {
    this.messageTargets.forEach((toast) => this.arrange(toast))
    this.hold = () => clearTimeout(this.timeout)
    this.release = () => this.schedule(2500)
    this.element.addEventListener("pointerenter", this.hold)
    this.element.addEventListener("pointerleave", this.release)
    this.element.addEventListener("touchstart", this.onTouchStart = (e) => { this.hold(); this.startX = e.touches[0].clientX }, { passive: true })
    this.element.addEventListener("touchend", this.onTouchEnd = (e) => {
      const moved = Math.abs((e.changedTouches[0]?.clientX ?? this.startX) - this.startX)
      moved > 60 ? this.dismiss() : this.release()
    }, { passive: true })
    this.schedule(this.readingTime())
  }

  disconnect() {
    clearTimeout(this.timeout)
    this.element.removeEventListener("pointerenter", this.hold)
    this.element.removeEventListener("pointerleave", this.release)
    this.element.removeEventListener("touchstart", this.onTouchStart)
    this.element.removeEventListener("touchend", this.onTouchEnd)
  }

  // "Request sent to Ada. They'll get your card when they accept." becomes a
  // headline and a detail line. One short sentence stays as it is.
  arrange(toast) {
    const text = toast.querySelector(".fc-toast-text")
    if (!text || text.dataset.arranged) return
    text.dataset.arranged = "1"
    const whole = text.textContent.replace(/\s+/g, " ").trim()
    const parts = whole.match(DASH) || whole.match(SENTENCE_END)
    if (!parts) {
      toast.classList.toggle("is-long", whole.length > 48)
      return
    }
    const head = document.createElement("span")
    head.className = "fc-toast-head"
    head.textContent = parts[1].replace(/[.!]$/, "")
    const more = document.createElement("span")
    more.className = "fc-toast-more"
    more.textContent = parts[2].charAt(0).toUpperCase() + parts[2].slice(1)
    text.replaceChildren(head, more)
    toast.classList.add("is-rich")
  }

  // About 14 characters a second, never less than 3.5s or more than 10s.
  readingTime() {
    const chars = this.messageTargets.reduce((n, t) => n + t.textContent.trim().length, 0)
    const error = this.messageTargets.some((t) => t.classList.contains("is-error"))
    return Math.min(10000, Math.max(3500, chars * 70 + (error ? 1500 : 0)))
  }

  schedule(ms) {
    clearTimeout(this.timeout)
    this.timeout = setTimeout(() => this.dismiss(), ms)
  }

  dismiss() {
    clearTimeout(this.timeout)
    this.element.classList.add("is-leaving")
    setTimeout(() => this.element.remove(), 260)
  }
}
