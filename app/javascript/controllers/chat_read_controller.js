import { Controller } from "@hotwired/stimulus"

// A message that arrives while its chat is open on screen has been read.
// Opening a chat marks it read on the server, but a message that came in
// afterwards only raised the unread count, which then stayed on the badge
// until the chat was opened again. This tells the server each time one
// arrives (or, if the screen was off or another tab was in front, when the
// chat is looked at again) and puts the numbers it answers with on the badges.
export default class extends Controller {
  static values = { url: String }

  connect() {
    this.pending = false
    this.observer = new MutationObserver((mutations) => {
      const theirs = mutations.some((m) => [ ...m.addedNodes ].some((n) => n.nodeType === Node.ELEMENT_NODE && n.classList.contains("is-theirs")))
      if (theirs) this.seen()
    })
    this.observer.observe(this.element, { childList: true })
    this.onVisible = () => { if (!document.hidden && this.pending) this.seen() }
    document.addEventListener("visibilitychange", this.onVisible)
  }

  disconnect() {
    this.observer?.disconnect()
    document.removeEventListener("visibilitychange", this.onVisible)
    clearTimeout(this.timer)
  }

  seen() {
    // On a phone the inbox list page carries a chat that isn't shown: not read.
    if (!this.element.getClientRects().length) return
    if (document.hidden) { this.pending = true; return }
    this.pending = false
    clearTimeout(this.timer) // several at once (a catch-up) need one request
    this.timer = setTimeout(() => this.send(), 150)
  }

  async send() {
    if (!this.hasUrlValue) return
    try {
      const token = document.querySelector('meta[name="csrf-token"]')?.content
      const response = await fetch(this.urlValue, {
        method: "POST", credentials: "same-origin",
        headers: { Accept: "application/json", "X-CSRF-Token": token || "" }
      })
      if (!response.ok) return
      window.dispatchEvent(new CustomEvent("badges:update", { detail: await response.json() }))
    } catch (_) {
      this.pending = true // offline: try again when the chat is next looked at
    }
  }
}
