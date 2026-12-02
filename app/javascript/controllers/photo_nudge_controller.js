import { Controller } from "@hotwired/stimulus"
import { rememberDismissal } from "../remember_dismissal"

// The "can we see your face?" nudge for members without a profile photo.
// Opens once the start screen has gone and no other dialog is open; it's
// remembered on the account as soon as it shows (once a month at most).
export default class extends Controller {
  static values = { key: String }

  connect() {
    this.timer = setTimeout(() => this.open(), 1500)
    this.element.addEventListener("click", (e) => { if (e.target === this.element) this.close() })
  }

  disconnect() { clearTimeout(this.timer) }

  open() {
    if (!this.element.isConnected || this.element.open) return
    if (document.getElementById("fc-splash")) { this.timer = setTimeout(() => this.open(), 400); return }
    if (document.querySelector("dialog[open]")) return
    rememberDismissal(this.keyValue)
    if (this.element.showModal) this.element.showModal()
    else this.element.setAttribute("open", "")
  }

  close() {
    this.element.classList.add("is-leaving")
    setTimeout(() => { if (this.element.open) this.element.close(); this.element.remove() }, 200)
  }
}
