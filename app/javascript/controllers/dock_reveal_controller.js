import { Controller } from "@hotwired/stimulus"

// The phone comment bar on a breath's page waits until the reader reaches the
// conversation, so the post (a comic, an article) gets the whole screen first.
// Slides away again if they scroll back up; never while they are writing
// (comment_dock.css keeps an open box in place).
export default class extends Controller {
  static targets = ["dock"]

  connect() {
    if (!("IntersectionObserver" in window) || !this.hasDockTarget) return
    this.observer = new IntersectionObserver(([entry]) => {
      const reached = entry.isIntersecting || entry.boundingClientRect.top < 0
      this.dockTarget.classList.toggle("is-away", !reached)
    }, { rootMargin: "0px 0px 25% 0px" })
    this.observer.observe(this.element)
  }

  disconnect() {
    this.observer?.disconnect()
  }
}
