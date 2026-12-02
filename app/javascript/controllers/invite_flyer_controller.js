import { Controller } from "@hotwired/stimulus"
import { rememberDismissal } from "../remember_dismissal"

// "Share the news": opens the member's personal invite flyer
// (share/invite_flyer.js, loaded on demand). As a one-time pop-up on the
// feed (popupKey set), it opens once the start screen has gone and nothing
// else is open, and is remembered on the account as soon as it shows.
let flyerModule
const loadFlyer = () => (flyerModule ||= import("../share/invite_flyer").catch((error) => { flyerModule = null; throw error }))

export default class extends Controller {
  static values = { card: Object, popupKey: String }

  connect() {
    if (this.popupKeyValue && this.element.tagName === "DIALOG") {
      this.timer = setTimeout(() => this.openPopup(), 2500)
      this.element.addEventListener("click", (e) => { if (e.target === this.element) this.close() })
    }
  }

  disconnect() { clearTimeout(this.timer) }

  openPopup() {
    if (!this.element.isConnected || this.element.open) return
    if (document.getElementById("fc-splash") || document.querySelector("dialog[open]")) { this.timer = setTimeout(() => this.openPopup(), 600); return }
    rememberDismissal(this.popupKeyValue)
    this.element.showModal()
  }

  close() {
    if (this.element.tagName !== "DIALOG") return
    this.element.close()
    this.element.remove()
  }

  async open(event) {
    event?.preventDefault()
    if (this.element.tagName === "DIALOG") this.close()
    try {
      const { openInviteFlyer } = await loadFlyer()
      await openInviteFlyer(this.cardValue)
    } catch {
      window.location.href = "/invite"
    }
  }
}
