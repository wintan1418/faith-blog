import { Controller } from "@hotwired/stimulus"

// The "Get the app" prompt (shared/_app_prompt). Appears a few seconds after
// the page opens, shows a phone only its own store, and stays away for a
// while once it has been closed or a store was chosen (remembered on this
// device, per place it appears).
const PREFIX = "brethreign:app-prompt:"
const DAY = 24 * 60 * 60 * 1000

export default class extends Controller {
  static targets = ["android", "ios"]
  static values = { key: String, delay: { type: Number, default: 4000 }, days: { type: Number, default: 7 }, trackUrl: String }

  connect() {
    if (this.snoozed() || this.installed()) return
    const ua = navigator.userAgent
    if (/Android/i.test(ua) && this.hasIosTarget) this.iosTarget.hidden = true
    if (/iPhone|iPad|iPod/i.test(ua) && this.hasAndroidTarget) this.androidTarget.hidden = true
    this.timer = setTimeout(() => this.show(), this.delayValue)
  }

  disconnect() { clearTimeout(this.timer) }

  show() {
    // Never on top of something the visitor is in the middle of.
    if (document.querySelector("dialog[open], .modal:not(.hidden), [data-app-prompt-wait]")) return
    const typing = document.activeElement?.closest?.("input, textarea, trix-editor, [contenteditable='true']")
    if (typing) return
    this.element.hidden = false
    requestAnimationFrame(() => this.element.classList.add("is-in"))
    this.track("app_shown")
  }

  dismiss() {
    this.track("app_dismiss")
    this.close(this.daysValue)
  }

  // They went to a store: don't ask again for a good while.
  chose(event) {
    this.track("app_store", event?.currentTarget === (this.hasIosTarget && this.iosTarget) ? "ios" : "android")
    this.close(30)
  }

  // Where tracking is on (the home page), count what visitors do with it.
  track(event, label = "") {
    if (!this.trackUrlValue) return
    const body = new FormData()
    body.append("event", event)
    body.append("label", label)
    try {
      if (!navigator.sendBeacon?.(this.trackUrlValue, body)) fetch(this.trackUrlValue, { method: "POST", body, keepalive: true })
    } catch (_) { /* counting must never get in the way */ }
  }

  close(days) {
    this.remember(days)
    this.element.classList.remove("is-in")
    setTimeout(() => { this.element.hidden = true }, 250)
  }

  // Added to the home screen as a web app counts as "has it".
  installed() {
    return window.matchMedia?.("(display-mode: standalone)").matches || window.navigator.standalone === true
  }

  snoozed() {
    try { return Number(localStorage.getItem(PREFIX + this.keyValue) || 0) > Date.now() } catch (_) { return false }
  }

  remember(days) {
    try { localStorage.setItem(PREFIX + this.keyValue, String(Date.now() + days * DAY)) } catch (_) { /* private mode */ }
  }
}
