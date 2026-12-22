import { Controller } from "@hotwired/stimulus"

// The composer's dock (posts/_composer): the ✨ and More buttons each open a
// tray above the tools, one at a time. Tapping the same button, pressing
// Escape or starting to type closes it again, so the words stay in front.
export default class extends Controller {
  static targets = ["tray", "toggle"]

  connect() {
    this.onKey = (event) => { if (event.key === "Escape" && this.openTray()) { event.stopPropagation(); this.close() } }
    this.onType = () => this.close()
    this.element.addEventListener("keydown", this.onKey)
    this.element.addEventListener("trix-focus", this.onType)
  }

  disconnect() {
    this.element.removeEventListener("keydown", this.onKey)
    this.element.removeEventListener("trix-focus", this.onType)
  }

  toggle(event) {
    const name = event.currentTarget.dataset.tray
    this.show(this.openTray()?.dataset.tray === name ? null : name)
  }

  close() { this.show(null) }

  openTray() { return this.trayTargets.find(tray => !tray.hidden) }

  show(name) {
    this.trayTargets.forEach(tray => { tray.hidden = tray.dataset.tray !== name })
    this.toggleTargets.forEach(button => {
      button.setAttribute("aria-expanded", button.dataset.tray === name ? "true" : "false")
    })
  }
}
