import { Controller } from "@hotwired/stimulus"

// Brings a message the member must see (a failed save, a setting that didn't
// take) into view and moves focus to it, so screen readers read it too.
// Waits a frame so it runs after Turbo has finished placing the page.
export default class extends Controller {
  connect() {
    this.frame = requestAnimationFrame(() => {
      const still = window.matchMedia("(prefers-reduced-motion: reduce)").matches
      this.element.scrollIntoView({ block: "center", behavior: still ? "auto" : "smooth" })
      this.element.focus({ preventScroll: true })
    })
  }

  disconnect() {
    cancelAnimationFrame(this.frame)
  }
}
