import { Controller } from "@hotwired/stimulus"

// The "Built by …" line in the footer (shared/_build_credit): opens a small
// card about who built the site. A native <dialog>, so Esc closes it and focus
// returns to the line; a click on the dimmed area around the card closes it too.
export default class extends Controller {
  static targets = ["card"]

  open() {
    if (this.cardTarget.open) return
    this.cardTarget.showModal ? this.cardTarget.showModal() : this.cardTarget.setAttribute("open", "")
  }

  close() {
    this.cardTarget.close ? this.cardTarget.close() : this.cardTarget.removeAttribute("open")
  }

  // The dialog element itself is the backdrop; the card's contents are inside .ocr-body.
  backdrop(event) {
    if (event.target === this.cardTarget) this.close()
  }

  disconnect() {
    if (this.hasCardTarget && this.cardTarget.open) this.close()
  }
}
