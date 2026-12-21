import { Controller } from "@hotwired/stimulus"

// The prayer-request card under the status row: one tap prays (the same 🙏
// reaction as in the viewer, so the author is told "… prayed for you"), then
// the card thanks you and folds away.
export default class extends Controller {
  static targets = [ "button" ]
  static values = { url: String }

  async pray() {
    const button = this.buttonTarget
    button.disabled = true
    try {
      const res = await fetch(this.urlValue, {
        method: "POST", credentials: "same-origin",
        headers: { "Content-Type": "application/json", Accept: "application/json",
                   "X-CSRF-Token": document.querySelector("meta[name=csrf-token]")?.content },
        body: JSON.stringify({ kind: "prayed" })
      })
      if (!res.ok) throw new Error()
      button.textContent = "Praying ✓"
      this.element.classList.add("is-done")
      setTimeout(() => { this.element.hidden = true }, 1400)
    } catch (_) {
      button.disabled = false
      button.textContent = "Try again"
    }
  }
}
