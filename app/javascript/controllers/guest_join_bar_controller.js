import { Controller } from "@hotwired/stimulus"

// The signed-out join bar (shared/_guest_join_bar) sits just above the
// phone tab bar. The tab bar's height changes with the device's safe area,
// so it is measured rather than guessed, and again when the screen turns.
export default class extends Controller {
  connect() {
    this.measure = this.measure.bind(this)
    this.measure()
    window.addEventListener("resize", this.measure)
  }

  disconnect() {
    window.removeEventListener("resize", this.measure)
  }

  measure() {
    const nav = document.querySelector(".fc-bottom-nav")
    const height = nav && getComputedStyle(nav).display !== "none" ? nav.getBoundingClientRect().height : 0
    this.element.style.setProperty("--gjb-nav", `${Math.round(height)}px`)
  }
}
