import { Controller } from "@hotwired/stimulus"

// One cheer emoji floating up the screen; it drifts a little left or right,
// then removes itself.
export default class extends Controller {
  connect() {
    this.element.style.left = `${8 + Math.random() * 84}%`
    this.element.style.setProperty("--lv-drift", `${Math.round(Math.random() * 80 - 40)}px`)
    this.timer = setTimeout(() => this.element.remove(), 2600)
  }

  disconnect() { clearTimeout(this.timer) }
}
