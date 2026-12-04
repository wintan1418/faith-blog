import { Controller } from "@hotwired/stimulus"

// "Watching now": this tab tells the server it's here every 30 seconds (only
// while it's visible) and shows the count that comes back.
export default class extends Controller {
  static values = { url: String }

  connect() {
    this.viewer = this.tabId()
    this.ping()
    this.timer = setInterval(() => this.ping(), 30000)
    this.onVisible = () => { if (!document.hidden) this.ping() }
    document.addEventListener("visibilitychange", this.onVisible)
  }

  disconnect() {
    clearInterval(this.timer)
    document.removeEventListener("visibilitychange", this.onVisible)
  }

  tabId() {
    try {
      let id = sessionStorage.getItem("lv:viewer")
      if (!id) {
        id = Array.from(crypto.getRandomValues(new Uint8Array(12)), b => b.toString(36).padStart(2, "0")).join("").slice(0, 24)
        sessionStorage.setItem("lv:viewer", id)
      }
      return id
    } catch (e) {
      return Math.random().toString(36).slice(2, 14) + Math.random().toString(36).slice(2, 14)
    }
  }

  async ping() {
    if (document.hidden || !this.urlValue) return
    try {
      const token = document.querySelector('meta[name="csrf-token"]')?.content || ""
      const body = new FormData()
      body.set("viewer", this.viewer)
      const resp = await fetch(this.urlValue, { method: "POST", body, headers: { "X-CSRF-Token": token, "Accept": "application/json" }, credentials: "same-origin" })
      if (!resp.ok) return
      const data = await resp.json()
      if (typeof data.watching === "number") {
        document.querySelectorAll("[data-live-watching]").forEach(el => { el.textContent = data.watching.toLocaleString() })
      }
    } catch (e) { /* offline: keep the last count */ }
  }
}
