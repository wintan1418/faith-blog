import { Controller } from "@hotwired/stimulus"

// The homepage's only motion: sections fade up a little (12px, 0.4s) as they
// come into view. Nothing moves by itself. Without JavaScript, without
// IntersectionObserver or with reduced motion, everything simply shows.
export default class extends Controller {
  connect() {
    const calm = window.matchMedia("(prefers-reduced-motion: reduce)").matches
    if (calm || !("IntersectionObserver" in window)) return

    const below = Array.from(this.element.querySelectorAll("[data-reveal]"))
      .filter((el) => el.getBoundingClientRect().top > window.innerHeight)
    if (below.length === 0) return

    // Only what's still below the fold starts hidden, so nothing on screen blinks.
    below.forEach((el) => el.classList.add("is-pending"))
    this.element.classList.add("is-animated")
    this.observer = new IntersectionObserver((entries) => {
      entries.forEach((entry) => {
        if (!entry.isIntersecting) return
        entry.target.classList.add("is-in")
        this.observer.unobserve(entry.target)
      })
    }, { rootMargin: "0px 0px -6% 0px", threshold: 0.1 })
    below.forEach((el) => this.observer.observe(el))
  }

  disconnect() {
    this.observer?.disconnect()
  }
}
