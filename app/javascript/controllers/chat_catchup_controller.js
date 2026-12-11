import { Controller } from "@hotwired/stimulus"

// An open chat that never misses a message. New messages normally arrive on the
// live stream, but on a phone that stream can drop without telling anyone: the
// app goes to the background, the network changes, the socket dies quietly.
// So the chat also asks the server for anything newer than the last message on
// screen: when it comes back into view, when the network returns, and on a slow
// timer while it is visible. Messages already on screen are left alone.
export default class extends Controller {
  static values = { url: String, every: { type: Number, default: 15 } }

  connect() {
    this.check = this.check.bind(this)
    this.onVisible = () => { if (!document.hidden) this.check() }
    document.addEventListener("visibilitychange", this.onVisible)
    window.addEventListener("online", this.check)
    window.addEventListener("pageshow", this.check)
    window.addEventListener("focus", this.check)
    this.timer = setInterval(() => { if (!document.hidden) this.check() }, this.everyValue * 1000)
  }

  disconnect() {
    document.removeEventListener("visibilitychange", this.onVisible)
    window.removeEventListener("online", this.check)
    window.removeEventListener("pageshow", this.check)
    window.removeEventListener("focus", this.check)
    clearInterval(this.timer)
  }

  lastId() {
    const items = this.element.querySelectorAll('[id^="message_"]')
    const last = items[items.length - 1]
    return last ? last.id.replace("message_", "") : ""
  }

  async check() {
    if (this.busy || !this.hasUrlValue) return
    this.busy = true
    try {
      const url = new URL(this.urlValue, window.location.origin)
      const after = this.lastId()
      if (after) url.searchParams.set("after", after)
      const response = await fetch(url, { headers: { Accept: "text/vnd.turbo-stream.html" }, credentials: "same-origin" })
      if (!response.ok) return
      const body = await response.text()
      if (body.trim() && window.Turbo) window.Turbo.renderStreamMessage(body)
    } catch (_error) {
      // Offline or mid-navigation: the next check tries again.
    } finally {
      this.busy = false
    }
  }
}
